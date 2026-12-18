# frozen_string_literal: true

require 'tempfile'
require 'fileutils'

require_relative 'errors'
require_relative 'block_header'
require_relative 'blocks'

class FlacInfo
  # The Stream class models the flac file as a whole. It contains an array of class objects that
  # represent the METADATA_BLOCK_DATA blocks in order and a pointer to the actual FRAME audio data.
  # A FLAC bitstream consists of the "fLaC" marker at the beginning of the stream, followed by a
  # mandatory metadata block (called the STREAMINFO block), any number of other metadata blocks,
  # then the audio frames.
  class Stream
    attr_reader :blocks

    def initialize(path)
      @filename = path.to_s.dup.freeze
      reload
    end

    def reload
      @blocks = []
      @frame_data_offset = nil
      @forced_rewrite = false
      @io = File.open(@filename, 'rb')
      parse_file
      self
    end

    # Metadata block accessors.
    #
    def streaminfo
      @blocks.find { |b| b.is_a?(Streaminfo) }
    end

    def seektable
      @blocks.find { |b| b.is_a?(Seektable) }
    end

    def cuesheet
      cuesheets.first
    end

    def cuesheets
      @blocks.grep(Cuesheet)
    end

    def vorbis_comment
      @blocks.find { |b| b.is_a?(VorbisComment) }
    end

    def applications
      @blocks.grep(Application)
    end

    def application
      applications.first
    end

    def pictures
      @blocks.grep(Picture)
    end

    def picture
      pictures.first
    end

    def paddings
      @blocks.grep(Padding)
    end

    def padding
      paddings.first
    end

    def dirty?
      @forced_rewrite || @blocks.any?(&:dirty?)
    end

    def path
      @filename
    end

    # End metadata block accessors.

    # SEEKTABLE block mutators
    #
    def delete_seektable
      delete_block(seektable)
    end

    # CUESHEET block mutators
    #
    def delete_cuesheet(index)
      cs = block_at(cuesheets, index, 'CUESHEET')
      @forced_rewrite = true
      delete_block(cs)
    end

    # PADDING block mutators
    #
    def add_padding(size)
      check_padding_size(size)
      @forced_rewrite = true
      new_block = Padding.from_scratch(size)
      append_block(new_block)
    end

    def delete_padding(index, force: true)
      pad = block_at(paddings, index, 'PADDING')
      @forced_rewrite = true if force
      delete_block(pad)
    end

    def resize_padding(index, size)
      pad = block_at(paddings, index, 'PADDING')
      check_padding_size(size)
      @forced_rewrite = true
      pad.resize(size)
    end

    def merge_padding
      pads = paddings
      raise Error, 'No padding blocks to merge' if pads.size < 2

      total = pads.sum(&:block_size)
      check_padding_size(total) # validate BEFORE changing anything
      pads.each { |p| delete_block(p) }
      add_padding(total)
    end

    def create_comment_block
      new_block = VorbisComment.from_scratch
      append_block(new_block)
    end

    # APPLICATION block mutators and writers
    #
    def create_application_block(app_id, payload)
      raise Error, 'Application ID must be an unsigned 32-bit integer' unless
        app_id.is_a?(Integer) && app_id.between?(0, 0xFFFFFFFF)

      raise Error, 'Payload must be a string' unless payload.is_a?(String)

      raise Error, 'Payload is too large to fit in metadata block' if payload.bytesize > 0xFFFFFF

      payload = [app_id].pack('N') + payload.b
      new_block = Application.from_scratch(payload)
      append_block(new_block)
    end

    def delete_application(index)
      app = block_at(applications, index, 'APPLICATION')
      @forced_rewrite = true
      delete_block(app)
    end

    def write_application(dest, index)
      app = block_at(applications, index, 'APPLICATION')
      File.binwrite(dest, app.raw_data)
      dest
    end

    # PICTURE block mutators and writers
    #
    def write_picture(n, outfile)
      raise Error, 'There is no METADATA_BLOCK_PICTURE' if pictures.empty?

      picture = pictures[n] if n.is_a?(Integer) && n >= 0
      raise Error, "Invalid index, no such PICTURE block: #{n.inspect}" if picture.nil?

      base = outfile || default_picture_basename(n)
      picture.save_pic_to_disk("#{base}.#{picture.extension}", @filename)
    end

    def delete_picture(index)
      pic = block_at(picture, index, 'PICTURE')
      @forced_rewrite = true
      delete_block(pic)
    end

    def add_picture(path, attributes)
      # We need to store the path to the image to embed, so we use source_offset as it is
      # meaningless/unused for a newly-created PICTURE block.
      raise Error, 'path must be a string' unless path.is_a?(String)

      attributes[:source_offset] = path
      attributes[:raw_data_length] = File.size(path)
      # Sanity check user args:
      # * all numeric args fit in 32-bit unsigned (we don't care if they are valid)
      # * description is valid UTF-8, mime_type is valid ASCII.
      if attributes.key?(:description_string)
        unless attributes[:description_string].dup.force_encoding(Encoding::UTF_8).valid_encoding?
          raise Error, 'Description string must be UTF-8 characters'
        end
      end

      if attributes.key?(:mime_type)
        unless attributes[:mime_type].dup.force_encoding(Encoding::ASCII).valid_encoding?
          raise Error, 'Mime type must be ASCII characters'
        end
      end

      %i[type_int colour_depth n_colours width height].each do |k|
        next unless attributes.key?(k)
        unless attributes[k].is_a?(Integer) && attributes[k] >= 0 && attributes[k] <= 4_294_967_295
          raise Error, "#{k} must be between 0 and 4,294,967,295"
        end

        # Emit a warning if image type is not valid.
        if k == :type_int && attributes[k].negative? && attributes[k] > 20
          Kernel.warn "Passing invalid value for #{k}: #{attributes[k]}"
        end
      end

      # Build and return the new PICTURE block.
      new_block = Picture.from_scratch(attributes)
      append_block(new_block)
    end

    # End block writer/mutator methods.

    # Write the flac file back to disk. We first try to write the changes in place if the padding
    # allows, and a forced-rewrite was not triggered. Otherwise, if a new file was specified, or the
    # full-rewrite is necessary, we write to a tmpfile then move to the specified path.
    def write_file_to_disk(filename)
      same_file = File.expand_path(filename || @filename) == File.expand_path(@filename)
      return unless dirty? || !same_file

      # fit_to_original_size? resizes padding as a side effect, so it must only run when we really
      # do write in place.
      if same_file && !@forced_rewrite && fit_to_original_size?
        write_in_place
      else
        write_tmp_file(filename)
      end
      reload if same_file
      self
    end

    # Return updated payload offset for the current in-memory view.
    def offset_of(block)
      pos = 4                       # Count "fLaC" stream marker.
      @blocks.each do |b|
        pos += 4                    # Count block header.
        return pos if b.equal?(block)

        pos += b.block_size
      end
      nil
    end

    private

    def check_padding_size(size)
      return if size.is_a?(Integer) && size.between?(0, 0xFFFFFF)

      raise Error, 'Size must be an Integer between 0 and 16777215'
    end

    def block_at(list, index, name)
      unless index.is_a?(Integer) && index.between?(0, list.size - 1)
        raise Error, "Invalid index: #{index.inspect}, no such #{name} block"
      end

      list[index]
    end

    def delete_block(block)
      @blocks.delete_if { |b| b.equal?(block) }
      block
    end

    def default_picture_basename(n)
      album = vorbis_comment ? vorbis_comment.tags['album'].to_s : ''
      album = sanitize_filename(album)
      "#{album.empty? ? 'flac_image' : album}#{n}"
    end

    def sanitize_filename(name)
      # scrub first: tr/gsub raise on invalid UTF-8
      name.scrub('_').gsub(%r{[/\\[:cntrl:]]}, '_')
    end

    def append_block(block)
      block.owner = self
      @blocks << block
      block
    end

    def read_header
      header = BlockHeader.read(@io)
      if header.offset + header.block_size > @io.size
        raise FlacInfo::ReadError, "#{@filename}: block extends past the end of the file"
      end

      klass = BLOCK_TYPES.fetch(header.type, Unknown)
      append_block(klass.new(@io, header))
      # resync to whatever the parser consumed.
      @io.seek(header.offset + header.block_size)
      header.is_last
    end

    def parse_file
      stream_marker = @io.read(4)
      #  First 4 bytes must be 0x66, 0x4C, 0x61, and 0x43
      if stream_marker != 'fLaC'
        raise ReadError, "#{@filename} does not appear to be a valid Flac file"
      end

      last = 0
      last = read_header until last == 1

      # The rest of the file is FRAME audio data.
      # We don't need to keep this in memory
      @frame_data_offset = @io.tell
      @frame_data_offset.freeze
    ensure
      @io.close
    end

    def new_total = 4 + @blocks.sum { |b| 4 + b.block_size }

    # True if the metadata can be made exactly the original size.
    def fit_to_original_size?
      slack = @frame_data_offset - new_total          # > 0: spare room, < 0: too big
      return true if slack.zero?

      pad = paddings.last or return false             # nothing can absorb it: full rewrite
      room = 4 + pad.block_size + slack               # the padding's new total (header + data)
      if room >= 4
        pad.resize(room - 4)
      elsif room.zero?
        @blocks.delete(pad) # exactly consumed: the block disappears
      else
        return false # 1-3 bytes left, or negative: can't
      end
      true
    end

    # This method serializes the header and block body for all blocks currently present into a
    # single buffer.
    def metadata_buffer
      buf = ''.b
      buf << 'fLaC'
      @blocks.each_with_index do |b, i|
        buf << b.serialize(@filename, i == @blocks.size - 1 ? 1 : 0)
      end
      buf
    end

    # If changes can be absorbed by a PADDING block, write the new metadata in place.
    def write_in_place
      # build EVERYTHING before touching the file: untouched blocks are read from it
      block_data = metadata_buffer
      unless block_data.bytesize == @frame_data_offset
        raise WriteError, 'aborting write: metadata size will overwrite audio frames'
      end

      File.open(@filename, 'r+b') { |f| f.write(block_data) }
    end

    # If a complete re-write is necessary, using a tmpfile is the fastest/safest approach.
    def write_tmp_file(filename = nil)
      outfile = filename || @filename

      # The type-checker was complaining, so we'll be defensive.
      raise WriteError, 'Frame data offset is missing' if @frame_data_offset.nil?

      # Get permissions of original file
      permissions = File.stat(path).mode & 0o777

      # Create a temporary file to safely stream the new data into.
      # This prevents us from corrupting the original file if the process crashes halfway through.
      Tempfile.create('FlacInfo') do |temp_file|
        temp_file.binmode

        # Write all the blocks to the temp file
        block_data = metadata_buffer
        temp_file.write(block_data)

        # Copy the audio frame data directly from the original file to the temp file.
        File.open(@filename, 'rb') do |original_file|
          IO.copy_stream(original_file, temp_file, nil, @frame_data_offset)
        end

        temp_file.flush
        temp_file.close

        # Replace the target file with the newly built temp file and set the same mode.
        FileUtils.mv(temp_file.path, outfile)
        File.chmod(permissions, outfile)
      end
    rescue StandardError => e
      raise WriteError, "error writing flac file: #{e.message}"
    end
  end
end
