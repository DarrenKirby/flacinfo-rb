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
      @blocks.any?(&:dirty?)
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
      new_block = Padding.from_scratch(size)
      new_block.owner = self
      @blocks << new_block
      new_block
    end

    def create_comment_block
      @blocks.last.is_last = 0
      new_block = VorbisComment.from_scratch
      @blocks << new_block
      # Return the instance.
      new_block
    end

    def create_application_block(app_id, payload)
      if app_id == 0x41544348 # FlacFile
        # TODO: build the correct header and prefix payload with it.
      end
      @blocks.last.is_last = 0
      new_block = Application.from_scratch(app_id, payload)
      @blocks << new_block
      # Return the instance
      new_block
    end

    def write_file_to_disk(filename)
      return unless dirty? || File.expand_path(filename) != File.expand_path(@filename)

      # We need to determine if we are writing in-place, or to a new file. In case of the former, we need to determine
      # whether our metadata fits in-place before the audio frames, or whether we need a complete rewrite.
      write_tmp_file(filename)
    end

    private

    def read_header
      header = BlockHeader.read(@io)
      klass = BLOCK_TYPES.fetch(header.type, Unknown)
      @blocks << klass.new(@io, header)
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

    # If a complete re-write is necessary, using a tmpfile is the fastest/safest approach.
    def write_tmp_file(filename = nil)
      outfile = filename || @filename

      # The type-checker was complaining, so we'll be defensive.
      raise WriteError, 'Frame data offset is missing' if @frame_data_offset.nil?

      # Create a temporary file to safely stream the new data into.
      # This prevents us from corrupting the original file if the process crashes halfway through.
      Tempfile.create('FlacInfo') do |temp_file|
        temp_file.binmode

        # Write all the blocks to the temp file
        @blocks.each do |block|
          temp_file.write(block.serialize(@filename))
        end

        # Copy the audio frame data directly from the original file to the temp file.
        File.open(@filename, 'rb') do |original_file|
          IO.copy_stream(original_file, temp_file, nil, @frame_data_offset)
        end

        temp_file.flush
        temp_file.close

        # Replace the target file with our newly built temp file
        FileUtils.mv(temp_file.path, outfile)
      end
    rescue StandardError => e
      raise WriteError, "error writing flac file: #{e.message}"
    end
  end
end
