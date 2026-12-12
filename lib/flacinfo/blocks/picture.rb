# frozen_string_literal: true

require_relative '../block'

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
      parse_picture unless new_block?
    end

    def self.from_scratch(attributes: {})
      # Type 6 is PICTURE
      # need a calculate_size method here
      header = FakeHeader.new(type: 6, block_size: 0, offset: nil)

      instance = new(nil, header)

      # Map all the attributes to the instance variables...
      instance.instance_variable_set(:@mime_type, attributes[:mime_type])
      instance.instance_variable_set(:@image_data, attributes[:image_data])
      # ... etc ...

      # Recalculate and set the true block_size now that the data is loaded
      instance.instance_variable_set(:@block_size, instance.calculate_size)

      instance.instance_variable_set(:@new, true)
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

    def save(path)
      File.binwrite(path, data)
      path
    end

    def serialize(filename, last)
      data = build_block_header(@type, @block_size, last)
      if @source_offset.nil?
        # What we do?
      else
        data += original_payload(filename)
      end
      data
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
