# frozen_string_literal: true

class FlacInfo
  # Used for instantiating block object types that don't exist in the parsed file.
  FakeHeader = Struct.new(:type, :block_size, :offset, :is_last, keyword_init: true)

  # BlockHeader knows how to parse the METADATA_BLOCK_HEADER. Every header is exactly 4 bytes in length. The first byte
  # contains a bit-flag which declares if it is the last block, and 7 bits which represent the type. The other 3 bytes
  # contain the length of the block, not including the header.
  class BlockHeader
    attr_reader :type, :block_size, :offset, :is_last

    def self.read(io)
      #  first bit = Last-metadata-block flag
      #  bits 2-8 = BLOCK_TYPE. See type_table above
      block_header = io.read(1).unpack1('C')
      is_last = (block_header >> 7) & 1
      type = block_header & 0x7F
      # 7-126 are reserved, and will be implemented as Unknown.
      # 127 is explicitly labelled as 'invalid' by the spec.
      raise FlacInfo::ReadError, 'Invalid block header type' if type == 127

      # block_size = "\u0000#{io.read(3)}".unpack1('N')
      block_size = io.read(3).unpack('Cn')[1]

      offset = io.tell
      new(type, block_size, offset, is_last)
    end

    def initialize(type, block_size, offset, is_last)
      @type       = type
      @block_size = block_size
      @offset     = offset
      @is_last    = is_last
    end
  end
end
