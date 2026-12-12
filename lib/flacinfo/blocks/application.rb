# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # This block is for use by third-party applications. The only mandatory field is a 32-bit
  # identifier. This ID is granted upon request to an application by the FLAC maintainers. The
  # remainder is of the block is defined by the registered application. The registered applications
  # are listed on the registration page: https://www.iana.org/assignments/flac/flac.xhtml
  class Application < Block
    FIELDS = %w[block_size offset id name data_size preview flac_file].freeze
    BLOCK_NAME = 'APPLICATION'
    PREVIEW_BYTES = 32
    attr_reader :id, :name, :data_size, :preview, :flac_file

    APP_ID = {
      '41544348' => 'FlacFile',
      '42534F4C' => 'beSolo',
      '42554753' => 'Bugs Player',
      '43756573' => 'GoldWave cue points',
      '46696361' => 'CUE Splitter',
      '46746F6C' => 'flac-tools',
      '4D4F5442' => 'MOTB MetaCzar',
      '4D505345' => 'MP3 Stream Editor',
      '4D754D4C' => 'MusicML: Music Metadata Language',
      '52494646' => 'Sound Devices RIFF chunk storage',
      '5346464C' => 'Sound Font FLAC',
      '534F4E59' => 'Sony Creative Software',
      '5351455A' => 'flacsqueeze',
      '54745776' => 'TwistedWave',
      '55495453' => 'UITS Embedding tools',
      '61696666' => 'FLAC AIFF chunk storage',
      '696D6167' => 'flac-image',
      '7065656D' => 'Parseable Embedded Extensible Metadata',
      '71667374' => 'QFLAC Studio',
      '72696666' => 'FLAC RIFF chunk storage',
      '74756E65' => 'TagTuner',
      '77363420' => 'FLAC Wave64 chunk storage',
      '78626174' => 'XBAT',
      '786D6364' => 'xmcd'
    }.freeze

    def initialize(io, header, payload: nil)
      super(header)
      @payload = payload
      raise FlacInfo::Error, 'a new APPLICATION block needs a payload' if new_block? && payload.nil?

      parse_application(io)
    end

    # def initialize(io, header, payload: nil)
    #   super(header)
    #   @io = io
    #   @payload = payload
    #   parse_application
    # end

    def self.from_scratch(payload)
      header = FakeHeader.new(type: 2, block_size: payload.bytesize, offset: nil)
      new(StringIO.new(payload), header, payload: payload)
    end

    # def self.from_scratch(payload)
    #   @dirty = true
    #   # Type 2 is APPLICATION
    #   header = FakeHeader.new(type: 2, block_size: payload.bytesize, offset: nil)
    #   @io = StringIO.new(payload, 'r')
    #
    #   new(@io, header, payload: payload)
    # end

    def flac_file?
      @id == '41544348'
    end

    # the full data (or the first `length` bytes), read when asked for
    def raw_data(length = nil)
      length = length.nil? ? @data_size : [length, @data_size].min
      return in_memory_payload.byteslice(@data_start, length) if new_block?
      raise Error, 'block is not attached to a file' if @owner.nil?

      original_bytes(@owner.path, @data_start, length)
    end

    def serialize(filename, last)
      data = build_block_header(@type, @block_size, last)
      data + (new_block? ? in_memory_payload : original_payload(filename))
    end

    private

    def in_memory_payload
      @payload or raise FlacInfo::Error, 'new APPLICATION block has no payload'
    end

    def parse_application(io)
      if @block_size < 4
        raise ReadError, "APPLICATION block is #{@block_size} bytes; it needs at least 4"
      end

      @id = read_exact(io, 4, 'application id').unpack1('H*')
      @name = APP_ID[@id.upcase].to_s
      @data_start = 4
      @data_size = @block_size - 4
      parse_flac_file_header(io) if flac_file?
      @preview = read_exact(io, [PREVIEW_BYTES, @data_size].min, 'data preview')
    rescue ReadError
      raise
    rescue StandardError => e
      raise ReadError, "Could not parse METADATA_BLOCK_APPLICATION: #{e.message}"
    end

    def parse_flac_file_header(io)
      desc_length = read_exact(io, 1, 'description length').unpack1('C')
      description = read_exact(io, desc_length, 'description')
      mime_length = read_exact(io, 1, 'mime type length').unpack1('C')
      mime_type   = read_exact(io, mime_length, 'mime type')
      @data_start += 2 + desc_length + mime_length
      @data_size = @block_size - @data_start
      raise ReadError, 'Flac File header is longer than the block' if @data_size.negative?

      @flac_file = { 'description' => description.force_encoding(Encoding::UTF_8),
                     'mime_type' => mime_type.force_encoding(Encoding::UTF_8) }
    end
  end
end
