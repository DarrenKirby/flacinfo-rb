# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # This is an optional block for storing seek points. It is possible to seek to any given sample in a FLAC stream without
  # a seek table, but the delay can be unpredictable since the bitrate may vary widely within a stream. By adding seek
  # points to a stream, this delay can be significantly reduced. Each seek point takes 18 bytes, so 1% resolution within a
  # stream adds less than 2k. There can be only one SEEKTABLE in a stream, but the table can have any number of seek
  # points. There is also a special 'placeholder' seekpoint which will be ignored by decoders but which can be used to
  # reserve space for future seek point insertion.
  class Seektable < Block
    attr_reader :seek_points, :points

    FIELDS = %w[offset block_size seek_points points].freeze
    BLOCK_NAME = 'SEEKTABLE'

    def initialize(io, header)
      super(header)
      @io = io
      parse_seektable
    end

    private

    def parse_points
      n = 0
      @seek_points.times do
        pt_arr = []
        pt_arr << @io.read(8).unpack1('Q>')
        pt_arr << @io.read(8).unpack1('Q>')
        pt_arr << @io.read(2).unpack1('S>')
        @points[n] = pt_arr
        n += 1
      end
    end

    def parse_seektable
      @seek_points = @block_size / 18
      @points = {}
      parse_points
    rescue StandardError => e
      raise FlacInfoReadError, "Could not parse METADATA_BLOCK_SEEKTABLE: #{e.message}"
    end

    ###
    def serialize(filename)
      payload = ''.b
      payload << build_block_header(@type, @block_size, @is_last)
      payload << File.binread(filename, @block_size, @offset)
    end
  end

end

