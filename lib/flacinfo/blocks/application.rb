# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # This block is for use by third-party applications. The only mandatory field is a 32-bit identifier. This ID is granted
  # upon request to an application by the FLAC maintainers. The remainder is of the block is defined by the registered
  # application. The registered applications are listed on the registration page:
  # https://www.iana.org/assignments/flac/flac.xhtml
  class Application < Block
    attr_reader :id, :name, :raw_data, :flac_file

    FIELDS = %w[block_size offset id name raw_data flac_file].freeze
    BLOCK_NAME = 'APPLICATION'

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

    def initialize(io, header)
      super(header)
      @io = io
      @payload = nil
      parse_application
    end

    def self.from_scratch(app_id, payload)
      # Type 2 is APPLICATION
      header = FakeHeader.new(type: 2, block_size: 4 + payload.bytesize, offset: nil)

      instance = new(nil, header)
      instance.instance_variable_set(:@id, app_id)
      instance.instance_variable_set(:@payload, payload)
      instance.instance_variable_set(:@new, true)
      instance.instance_variable_set(:@dirty, true)

      instance
    end

    private

    # See http://firestuff.org/flacfile/
    def parse_flac_file_contents(size)
      @flac_file = {}
      desc_length = @io.read(1).unpack1('C')
      @flac_file['description'] = @io.read(desc_length)
      mime_length = @io.read(1).reverse.unpack1('C')
      @flac_file['mime_type'] = @io.read(mime_length)
      size = size - 2 - desc_length - mime_length
      @flac_file['raw_data'] = @io.read(size)
    rescue StandardError => e
      raise FlacInfoReadError, "Could not parse Flac File data: #{e.message}"
    end

    def parse_application
      @id = @io.read(4).unpack1('H*')
      @name = APP_ID[@id.upcase].to_s

      #  We only know how to parse data from 'Flac File'...
      if @id == '41544348'
        parse_flac_file_contents(@block_size - 4)
      else
        @raw_data = @io.read(@block_size - 4)
      end
    rescue StandardError => e
      raise FlacInfoReadError, "Could not parse METADATA_BLOCK_APPLICATION: #{e.message}"
    end

    # TODO: define serialize method
    def serialize(filename, last)
      if @source_offset.nil?
        # Newly created application block
      else
        # Unchanged, read from original file
        data = build_block_header(@type, @block_size, last)
        data + original_payload(filename)
      end
    end

  end
end

