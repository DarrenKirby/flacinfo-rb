# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # This block allows for an arbitrary amount of padding. The contents of a PADDING block have no meaning. This block is
  # useful when it is known that metadata will be edited after encoding; the user can instruct the encoder to reserve a
  # PADDING block of sufficient size so that when metadata is added, it will simply overwrite the padding (which is
  # relatively quick) instead of having to insert it into the right place in the existing file (which would normally
  # require rewriting the entire file).
  class Padding < Block
    FIELDS = %w[offset block_size].freeze
    BLOCK_NAME = 'PADDING'

    def initialize(io, header)
      super(header)
      @io = io
      parse_padding unless new_block?
    end

    def self.from_scratch(size)
      new(nil, FakeHeader.new(type: 1, block_size: size, offset: nil, is_last: 1))
    end

    def resize(size)
      @block_size = size
      @dirty = true
    end

    def serialize(filename, last)
      payload = dirty? ? "\0".b * @block_size : original_payload(filename)
      build_block_header(@type, payload.bytesize, last) + payload
    end

    private

    def parse_padding
      # Padding is just zero-bytes * block_size, so there's nothing really to parse. We just need to fast-forward to the
      # end of the padding block.
      @io.seek(@block_size, IO::SEEK_CUR)
    rescue StandardError => e
      raise ReadError, "Could not parse METADATA_BLOCK_PADDING: #{e.message}"
    end

  end
end
