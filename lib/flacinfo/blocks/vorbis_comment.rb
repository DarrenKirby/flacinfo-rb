# frozen_string_literal: true

require_relative '../block'
require_relative '../tags'

class FlacInfo
  # This block is for storing a list of human-readable name/value pairs. Values are encoded using
  # UTF-8. It is an implementation of the Vorbis comment specification (without the framing bit).
  # This is the only officially supported tagging mechanism in FLAC. There may be only one
  # VORBIS_COMMENT block in a stream. In some external documentation, Vorbis comments are called
  # FLAC tags to lessen confusion.
  class VorbisComment < Block
    attr_reader :vendor_tag

    BLOCK_NAME = 'VORBIS_COMMENT'
    FIELDS = %w[offset block_size vendor_tag comment].freeze

    def initialize(io, header)
      super(header)
      @comment = []

      # If io is nil, we've a new block, not in the file.
      if io.nil?
        @vendor_tag = "FlacInfo-rb version #{FLAC_INFO_VERSION}"
        @dirty = true
        @block_size = comments_payload_size
      else
        parse_vorbis_comments(io)
      end
    end

    def self.from_scratch
      header = FakeHeader.new(type: 4, block_size: 0, offset: nil)
      new(nil, header)
    end

    # Read-only: a frozen copy (the strings inside are frozen too).
    def comment
      @comment.dup.freeze
    end

    # A live Hash-like view of the comments; a block is always its own source.
    # FIXME: commented this out
    # and removed tags from FIELDS, as tags are semantically separate from the vorbis_comment block.
    # 'tags' should only be accessible via stream class.
    # def tags
    #   @tags ||= Tags.new(Tags::BlockSource.new(self))
    # end

    # :nodoc: For FlacInfo::Tags only.
    def modify_comments!
      yield @comment
      @block_size = comments_payload_size
      @dirty = true
      self
    end

    def serialize(filename, last)
      packed_tags = dirty? ? build_vorbis_comment_block : original_payload(filename)
      build_block_header(@type, packed_tags.bytesize, last) + packed_tags
    end

    private

    def comments_payload_size
      4 + @vendor_tag.bytesize + 4 + @comment.sum { |c| 4 + c.bytesize }
    end

    def parse_vorbis_comments(io)
      vendor_length = read_exact(io, 4, 'vendor length').unpack1('L<')
      @vendor_tag = read_exact(io, vendor_length, 'vendor string').force_encoding(Encoding::UTF_8)

      count = read_exact(io, 4, 'comment count').unpack1('L<')
      count.times do |n|
        length = read_exact(io, 4, "length of comment #{n}").unpack1('L<')
        @comment << read_exact(io, length, "comment #{n}").force_encoding(Encoding::UTF_8).freeze
      end
    rescue ReadError
      raise
    rescue StandardError => e
      raise ReadError, "Could not parse VORBIS_COMMENT block: #{e.message}"
    end

    def build_vorbis_comment_block
      payload = ''.b
      payload << [@vendor_tag.bytesize].pack('V') << @vendor_tag.b
      payload << [@comment.length].pack('V')
      @comment.each { |c| payload << [c.bytesize].pack('V') << c.b }
      payload
    rescue StandardError => e
      raise WriteError, "Could not build VORBIS_COMMENT block: #{e.message}"
    end
  end
end
