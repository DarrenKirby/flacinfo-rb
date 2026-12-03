# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # 'Unknown' blocks are present when a METADATA_BLOCK has type 7-126, which are reserved for future use as per the spec.
  # The presence of one of these types likely indicates an invalid block, but we present it as unknown to be future-proof,
  # that is, the spec recommends ignoring blocks we don't understand.
  class Unknown < Block
    FIELDS = %w[offset block_size].freeze
    BLOCK_NAME = 'UNKNOWN'

    def initialize(io, header)
      super(header)
      @io = io
      skip_unknown
    end

    # Just fast-forward over the block.
    def skip_unknown
      @io.seek(@block_size, IO::SEEK_CUR)
    end

    def serialize(filename)
      data = build_block_header(@type, @block_size, @is_last)
      data + File.binread(filename, @block_size, @offset)
    end
  end
end
