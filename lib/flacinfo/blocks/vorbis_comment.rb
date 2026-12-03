# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # This block is for storing a list of human-readable name/value pairs. Values are encoded using UTF-8. It is an
  # implementation of the Vorbis comment specification (without the framing bit). This is the only officially supported
  # tagging mechanism in FLAC. There may be only one VORBIS_COMMENT block in a stream. In some external documentation,
  # Vorbis comments are called FLAC tags to lessen confusion.
  class VorbisComment < Block
    attr_reader :tags, :comment, :vendor_tag

    BLOCK_NAME = 'VORBIS_COMMENT'
    FIELDS = %w[offset block_size vendor_tag comment tags].freeze

    def initialize(io, header)
      super(header)
      @io = io
      @tags = {}
      @comment = []
      @new = false
      @dirty = false

      parse_vorbis_comments
    end

    def self.from_scratch
      # Build a fake header.
      header = FakeHeader.new(type: 4, block_size: 0, offset: nil, is_last: true)

      # Call new with a nil IO and the fake header
      instance = new(nil, header)

      # Customize the state
      instance.instance_variable_set(:@vendor_tag, "FlacInfo version #{FLAC_INFO_VERSION}")
      instance.instance_variable_set(:@new, true)
      instance.instance_variable_set(:@dirty, true)

      instance
    end

    # def add_comment(str)
    #   @comment << str
    #   split_comment(str) # Add to tags hash.
    #   @dirty = true
    # end
    #
    # def delete_comment(key)
    #   # Remove all matching strings from the array (e.g. "Artist=...")
    #   @comment.reject! { |c| c.start_with?("#{key}=") }
    #   @tags.delete(key) # Remove it from the hash
    #   @dirty = true
    # end

    private

    def split_comment(str)
      k, v = str.split('=', 2)
      # TODO: reconcile this with comment_add() UI method.
      # Vorbis spec says we can have more than one identical comment ie:
      # comment[0]="Artist=Charlie Parker"
      # comment[1]="Artist=Miles Davis"
      # so we just append the second and subsequent values to the first
      @tags[k] = if @tags.key?(k)
                   "#{@tags[k]}, #{v}"
                 else
                   v
                 end
    end

    def split_comments
      @comment.each do |c|
        split_comment(c)
      end
    end

    def parse_vorbis_comments
      vendor_length = @io.read(4).unpack1('L<')
      @vendor_tag = @io.read(vendor_length)

      user_comment_list_length = @io.read(4).unpack1('L<')
      n = 0
      user_comment_list_length.times do
        length = @io.read(4).unpack1('L<')
        @comment[n] = @io.read(length).force_encoding('UTF-8')
        n += 1
      end

      # Ensure comment array is immutable
      @comment.freeze

      split_comments
    rescue StandardError => e
      raise FlacInfoReadError, "Could not parse METADATA_BLOCK_VORBIS_COMMENT: #{e.message}"
    end

    def build_vorbis_comment_block
      # Initialize an empty string, forced to binary encoding (.b)
      payload = ''.b

      vendor = @vendor_tag.to_s
      payload << [vendor.bytesize].pack('V')
      payload << vendor

      payload << [@comment.length].pack('V')

      @comment.each do |c|
        payload << [c.bytesize].pack('V')
        payload << c.to_s
      end

      payload
    rescue StandardError => e
      raise FlacInfoWriteError, "Could not build METADATA_BLOCK_VORBIS_COMMENT: #{e.message}"
    end

    def serialize(filename)
      packed_tags = if @new || @dirty
                      build_vorbis_comment_block
                    else
                      File.binread(filename, @block_size, @offset)
                    end
      data = build_block_header(@type, packed_tags.bytesize, @is_last)
      data + packed_tags
    end
  end

end

