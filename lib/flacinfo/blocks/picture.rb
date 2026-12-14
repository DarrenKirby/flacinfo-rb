# frozen_string_literal: true

require_relative '../block'
require_relative '../image_probe'

class FlacInfo
  # This block is for storing pictures associated with the file, most commonly cover art from CDs.
  # There may be more than one PICTURE block in a file. The picture format is similar to the APIC
  # frame in ID3v2. The PICTURE block has a type, MIME type, and UTF-8 description like ID3v2, and
  # supports external linking via URL (though this is discouraged). The differences are that there
  # is no uniqueness constraint on the description field, and the MIME type is mandatory. The FLAC
  # PICTURE block also includes the resolution, colour depth, and palette size so that the client
  # can search for a suitable picture without having to scan them all.
  class Picture < Block
    attr_reader :type_int, :type_string, :description_string, :mime_type, :colour_depth, :n_colours,
                :width, :height, :raw_data_offset, :raw_data_length

    PICTURE_TYPE = ['Other', '32x32 pixels file icon', 'Other file icon', 'Cover (front)',
                    'Cover (back)', 'Leaflet page', 'Media', 'Lead artist/lead performer/soloist',
                    'Artist/performer', 'Conductor', 'Band/Orchestra', 'Composer',
                    'Lyricist/text writer', 'Recording Location', 'During recording',
                    'During performance', 'Movie/video screen capture', 'A bright coloured fish',
                    'Illustration', 'Band/artist logotype', 'Publisher/Studio logotype'].freeze
    FIELDS = %w[offset block_size type_int type_string description_string mime_type colour_depth
                n_colours width height raw_data_offset raw_data_length].freeze
    BLOCK_NAME = 'PICTURE'

    def initialize(io, header)
      super(header)
      @io = io
      parse_picture unless @io.nil?
    end

    def self.from_scratch(attributes)
      # Type 6 is PICTURE
      header = FakeHeader.new(type: 6, block_size: 0, offset: nil)
      instance = new(nil, header)
      info = ImageProbe.call(File.binread(attributes[:source_offset]))
      # Fields in info are:
      # :mime_type, :width, :height, :depth, :colours
      type_int = attributes[:type_int] || 0
      desc_str = attributes[:description_string] || ''
      m_type = info.mime_type || attributes[:mime_type] || ''
      len = attributes[:raw_data_length]

      # Set the instance vars
      instance.instance_variable_set(:@type_int, type_int)
      instance.instance_variable_set(:@type_string, PICTURE_TYPE[type_int])
      instance.instance_variable_set(:@description_string, desc_str)
      instance.instance_variable_set(:@mime_type, m_type)
      instance.instance_variable_set(:@colour_depth, info.depth || attributes[:colour_depth] || 0)
      instance.instance_variable_set(:@n_colours, info.colours || attributes[:n_colours] || 0)
      instance.instance_variable_set(:@width, info.width || attributes[:width] || 0)
      instance.instance_variable_set(:@height, info.height || attributes[:height] || 0)
      instance.instance_variable_set(:@source_offset, attributes[:source_offset])
      instance.instance_variable_set(:@raw_data_length, len)

      # Recalculate and set the true block_size now that the data is loaded
      # 8 fixed-size 4 byte integer values
      b_size = 32
      # Size of variable text fields
      b_size += desc_str.bytesize
      b_size += m_type.bytesize
      # Set raw data offset to sentinel value 0. It's meaningless for a new block.
      instance.instance_variable_set(:@raw_data_offset, 0)
      # block size is b_size + The size of the raw picture data itself
      instance.instance_variable_set(:@block_size, b_size + len)
      instance.instance_variable_set(:@dirty, true)
      instance
    end

    # Picture: replaces Picture.write_to_file
    def extension
      mime = mime_type.to_s
      raise Error, 'picture data is a URL (MIME type "-->"), not image bytes' if mime == '-->'

      subtype = mime.split('/', 2)[1].to_s
      subtype = 'svg' if subtype == 'svg+xml'
      # nothing path-like survives
      subtype.match?(/\A[A-Za-z0-9][A-Za-z0-9.+_-]*\z/) ? subtype : 'bin'
    end

    def data
      raise Error, 'picture is not attached to a file' if @owner.nil?

      # The image bytes are the last field of a PICTURE block.
      original_payload(@owner.path).byteslice(-@raw_data_length, @raw_data_length)
    end

    def save_pic_to_disk(out_file, in_file)
      data = File.binread(in_file, raw_data_length, raw_data_offset)
      File.binwrite(out_file, data)
      out_file
    end

    def serialize(filename, last)
      data = build_block_header(@type, @block_size, last)
      data + if @source_offset.is_a?(String)
               build_payload
             else
               original_payload(filename)
             end
    end

    def build_payload
      pic_data = File.binread(@source_offset)
      [
        @type_int,
        @mime_type.bytesize,
        @mime_type,
        @description_string.bytesize,
        @description_string,
        @width,
        @height,
        @colour_depth,
        @n_colours,
        pic_data.bytesize,
        pic_data
      ].pack('NNa*Na*NNNNNa*')
    end

    private

    def parse_picture
      @type_int           = @io.read(4).unpack1('L>')
      @type_string        = PICTURE_TYPE[@type_int]
      mime_length         = @io.read(4).unpack1('L>')
      @mime_type          = @io.read(mime_length)
      description_length  = @io.read(4).unpack1('L>')
      @description_string = @io.read(description_length)
      @width              = @io.read(4).unpack1('L>')
      @height             = @io.read(4).unpack1('L>')
      @colour_depth       = @io.read(4).unpack1('L>')
      @n_colours          = @io.read(4).unpack1('L>')
      @raw_data_length    = @io.read(4).unpack1('L>')
      @raw_data_offset    = @io.tell
      # Fast-forward over the picture data to the next block header.
      @io.seek(@raw_data_length, IO::SEEK_CUR)
    rescue StandardError => e
      raise FlacInfoReadError, "Could not parse METADATA_BLOCK_PICTURE: #{e.message}"
    end
  end
end
