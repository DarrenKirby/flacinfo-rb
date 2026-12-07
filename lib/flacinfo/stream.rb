# frozen_string_literal: true

require 'tempfile'
require 'fileutils'

require_relative 'errors'
require_relative 'block_header'
require_relative 'blocks'

class FlacInfo
  # The Stream class models the flac file as a whole. It contains an array of class objects that represent the
  # METADATA_BLOCK_DATA blocks in order and a pointer to the actual FRAME audio data. A FLAC bitstream consists of the
  # "fLaC" marker at the beginning of the stream, followed by a mandatory metadata block (called the STREAMINFO block),
  # any number of other metadata blocks, then the audio frames.
  class Stream
    attr_reader :blocks

    def initialize(path)
      @filename = path.to_s.dup.freeze
      @blocks = []
      @frame_data_offset = nil
      # Forced rewrite is necessary in case the user deletes a block of any type. They probably expect a deleted block
      # to result in a smaller filesize. We set this flag to signal a full rewrite of the file rather than replacing
      # deleted blocks with an equivalent sized padding block, as some software does.
      @forced_rewrite = false
      @io = File.open(@filename, 'rb')
      parse_file
    end

    # This block must be present at position 0.
    def streaminfo
      @blocks.find { |b| b.is_a?(Streaminfo) }
    end

    # These blocks can occur 0 or 1 time.
    def seektable
      @blocks.find { |b| b.is_a?(Seektable) }
    end

    def cuesheet
      @blocks.find { |b| b.is_a?(Cuesheet) }
    end

    def vorbis_comment
      @blocks.find { |b| b.is_a?(VorbisComment) }
    end

    # These blocks may occur 0 or more times.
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

    # payload offset if the file were saved right now
    def offset_of(block)
      pos = 4                       # "fLaC"
      @blocks.each do |b|
        pos += 4                    # block header
        return pos if b.equal?(block)

        pos += b.block_size
      end
      nil
    end

    def add_padding(size)
      raise Error 'Size must be between 0 and 16777215' if size.negative? || size > 0xFFFFFF

      new_block = Padding.from_scratch(size)
      append_block(new_block)
    end

    def delete_padding(index)
      raise Error, "Invalid index: #{index}, no such PADDING block" if paddings.size <= index

      @forced_rewrite = true
      @blocks.delete(paddings[index])
    end

    def resize_padding(index, size)
      raise Error, "Invalid index: #{index}, no such PADDING block" if paddings.size <= index

      @forced_rewrite = true
      pad = paddings[index]
      pad.resize(size)
    end

    def create_comment_block
      new_block = VorbisComment.from_scratch
      append_block(new_block)
    end

    def create_application_block(app_id, payload)
      if app_id == 0x41544348 # FlacFile
        # TODO: build the correct header and prefix payload with it.
      end
      new_block = Application.from_scratch(app_id, payload)
      append_block(new_block)
    end

    def write_picture(n, outfile)
      raise Error, 'There is no METADATA_BLOCK_PICTURE' if pictures.empty?

      picture = pictures[n] if n.is_a?(Integer) && n >= 0 # 1-based, as in 1.x
      raise Error, "Invalid index, no such picture: #{n.inspect}" if picture.nil?

      base = outfile || default_picture_basename(n)
      picture.save("#{base}.#{picture.extension}")
    end

    def delete_picture(index)
      raise Error, "Invalid index: #{index}, no such PICTURE block" if pictures.size <= index

      @forced_rewrite = true
      @blocks.delete(pictures[index])
    end

    def write_file_to_disk(filename)
      return unless dirty? || File.expand_path(filename) != File.expand_path(@filename)

      # We need to determine if we are writing in-place, or to a new file. In case of the former, we need to determine
      # whether our metadata fits in-place before the audio frames, or whether we need a complete rewrite.
      write_tmp_file(filename)
    end

    private

    def default_picture_basename(n)
      album = vorbis_comment ? vorbis_comment.tags['album'].to_s : ''
      album = sanitize_filename(album)
      "#{album.empty? ? 'flac_image' : album}#{n}"
    end

    def sanitize_filename(name)
      name.scrub('_').gsub(%r{[/\\[:cntrl:]]}, '_') # scrub first: tr/gsub raise on invalid UTF-8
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
      @io.seek(header.offset + header.block_size)   # resync, whatever the parser consumed
      header.is_last
    end

    def parse_file
      stream_marker = @io.read(4)
      #  First 4 bytes must be 0x66, 0x4C, 0x61, and 0x43
      raise ReadError, "#{@filename} does not appear to be a valid Flac file" if stream_marker != 'fLaC'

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
    def fit_to_original_size
      slack = @frame_data_offset - new_total          # > 0: spare room, < 0: too big
      return true if slack.zero?

      pad = paddings.last or return false             # nothing can absorb it: full rewrite
      room = 4 + pad.block_size + slack               # the padding's new total (header + data)
      if room >= 4
        pad.resize(room - 4)
      elsif room.zero?
        delete_block(pad) # exactly consumed: the block disappears
      else
        return false # 1-3 bytes left, or negative: can't
      end
      true
    end

    def metadata_buffer
      # The flac header 'fLaC' is included as part of the streaminfo block serialize method.
      buf = ''.b
      @blocks.each_with_index { |b, i| buf << b.serialize(@filename, i == @blocks.size - 1 ? 1 : 0) }
      buf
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
