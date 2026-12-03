# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # This block has information about the whole stream, like sample rate, number of channels, total number of samples, etc.
  # It must be present as the first metadata block in the stream. Other metadata blocks may follow, and ones that the
  # decoder doesn't understand, it will skip.
  class Streaminfo < Block
    attr_reader :minimum_block, :maximum_block, :minimum_frame, :maximum_frame, :samplerate, :channels, :bits_per_sample,
                :total_samples, :md5

    FIELDS = %w[offset block_size minimum_block maximum_block minimum_frame maximum_frame samplerate channels
                bits_per_sample total_samples md5].freeze
    BLOCK_NAME = 'STREAMINFO'

    def initialize(io, header)
      super(header)
      @io = io
      parse_streaminfo
    end

    private

    def parse_channels_and_samples
      #  64 bits in big-endian order
      value = @io.read(8).unpack1('Q>')
      #  20 bits :: Sample rate in Hz.
      @samplerate = (value >> 44) & 0xFFFFF
      #  3 bits :: (number of channels) - 1.
      @channels = ((value >> 41) & 0x7) + 1
      #  5 bits :: (bits per sample) - 1.
      @bits_per_sample = ((value >> 36) & 0x1F) + 1
      #  36 bits :: Total samples in stream.
      @total_samples = value & 0xFFFFFFFFF
    end

    def parse_blocks_and_frames
      @minimum_block = @io.read(2).unpack1('n*')
      @maximum_block = @io.read(2).unpack1('n*')
      bytes = @io.read(3).bytes
      @minimum_frame = (bytes[0] << 16) | (bytes[1] << 8) | bytes[2]
      bytes = @io.read(3).bytes
      @maximum_frame = (bytes[0] << 16) | (bytes[1] << 8) | bytes[2]
    end

    def parse_streaminfo
      parse_blocks_and_frames
      parse_channels_and_samples

      # 128 bits :: MD5 signature of the unencoded audio data.
      @md5 = @io.read(16).unpack1('H32')
    rescue StandardError => e
      raise FlacInfo::ReadError, "Could not parse METADATA_BLOCK_STREAMINFO: #{e.message}"
    end

    # Return a byte-representation of the stream marker, STREAMINFO header, and STREAMINFO block. The only thing that
    # could have possibly changed is whether it's the last block or not. Size and content is persistent no matter what
    # else in the Stream object may have changed, so we just read it from the original file.
    def serialize(filename)
      payload = ''.b
      payload << 'fLaC'
      payload << build_block_header(@type, @block_size, @is_last)
      payload << File.binread(filename, @block_size, @offset)
    end
  end

end

