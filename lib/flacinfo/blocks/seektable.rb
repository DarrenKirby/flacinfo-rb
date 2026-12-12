# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # This is an optional block for storing seek points. It is possible to seek to any given sample in
  # a FLAC stream without a seek table, but the delay can be unpredictable since the bitrate may
  # vary widely within a stream. By adding seek points to a stream, this delay can be significantly
  # reduced. Each seek point takes 18 bytes, so 1% resolution within a stream adds less than 2k.
  # There can be only one SEEKTABLE in a stream, but the table can have any number of seek points.
  # There is also a special 'placeholder' seek point which will be ignored by decoders but which can
  # be used to reserve space for future seek point insertion.
  class Seektable < Block
    # A seek point whose sample number is all 1 bits is a placeholder: decoders ignore it, and it
    # only reserves space for seek points to be added later.
    PLACEHOLDER_SAMPLE = 0xFFFFFFFFFFFFFFFF

    SeekPoint = Struct.new(:sample_number, :offset, :frame_samples) do
      def placeholder? = sample_number == PLACEHOLDER_SAMPLE

      def inspect
        return '#<SeekPoint placeholder>' if placeholder?

        "#<SeekPoint sample=#{sample_number} offset=#{offset} samples=#{frame_samples}>"
      end
    end

    attr_reader :points

    FIELDS = %w[offset block_size seek_points points].freeze
    BLOCK_NAME = 'SEEKTABLE'

    def initialize(io, header)
      super(header)
      @points = []
      parse_seektable(io)
    end

    # Derived from the points, so the two can never disagree.
    def seek_points
      @points.size
    end

    def serialize(filename, last)
      build_block_header(@type, @block_size, last) + original_payload(filename)
    end

    private

    # Bytes beyond a whole number of 18-byte points are ignored here, and preserved on save
    # because serialize copies the original payload.
    def parse_seektable(io)
      (@block_size / 18).times do
        sample_number, offset, frame_samples =
          read_exact(io, 18, 'seek point').unpack('Q>Q>S>')
        @points << SeekPoint.new(sample_number, offset, frame_samples)
      end
    rescue FlacInfo::ReadError
      raise
    rescue StandardError => e
      raise FlacInfo::ReadError, "Could not parse METADATA_BLOCK_SEEKTABLE: #{e.message}"
    end
  end
end
