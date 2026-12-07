# frozen_string_literal: true

class FlacInfo
  # Used for instantiating block object types that don't exist in the parsed file.
  FakeHeader = Struct.new(:type, :block_size, :offset, keyword_init: true)

  # BlockHeader knows how to parse the METADATA_BLOCK_HEADER. Every header is exactly 4 bytes in length. The first byte
  # contains a bit-flag which declares if it is the last block, and 7 bits which represent the type. The other 3 bytes
  # contain the length of the block, not including the header. The practical upshot of this is that the absolute maximum
  # size of any one metadata block in a flac file is 16,777,215 bytes. That ought to be enough for anyone.
  class BlockHeader
    attr_reader :type, :block_size, :offset, :is_last

    def self.read(io)
      # First, just check the header is sane.
      bytes = io.read(4)
      raise FlacInfo::ReadError, 'unexpected end of file reading a metadata block header' unless bytes&.bytesize == 4

      word = bytes.unpack1('N')
      #  first bit = Last-metadata-block flag
      #  bits 2-8 = BLOCK_TYPE. See type_table above
      is_last = word >> 31
      type = (word >> 24) & 0x7F
      # 7-126 are reserved, and will be implemented as Unknown.
      # 127 is explicitly labelled as 'invalid' by the spec.
      raise FlacInfo::ReadError, 'Invalid block header type' if type == 127

      block_size = word & 0xFFFFFF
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
