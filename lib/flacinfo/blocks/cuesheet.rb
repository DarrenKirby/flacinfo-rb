# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # This block is for storing various information that can be used in a cue sheet. It supports track and index points,
  # compatible with Red Book CD digital audio discs, as well as other CD-DA metadata such as media catalogue number and
  # track ISRCs. The CUESHEET block is especially useful for backing up CD-DA discs, but it can be used as a general
  # purpose cueing mechanism for playback.
  class Cuesheet < Block
    attr_reader :media_catalog_number, :lead_in, :is_cd, :n_tracks, :cuesheet_tracks

    FIELDS = %w[offset block_size media_catalog_number lead_in is_cd n_tracks cuesheet_tracks].freeze
    BLOCK_NAME = 'CUESHEET'

    Track = Struct.new(
      :offset,
      :track_number,
      :isrc,
      :type,
      :preemphasis,
      :indices
    )

    def initialize(io, header)
      super(header)
      @io = io
      @cuesheet_tracks = []
      parse_cuesheet
    end

    private

    def parse_cuesheet_track
      track = Track.new
      track.offset = @io.read(8).unpack1('Q>')
      track.track_number = @io.read(1).unpack1('C')
      raw_isrc = @io.read(12)
      track.isrc = raw_isrc unless raw_isrc == "\0" * 12
      raw_byte = @io.read(1).unpack1('C')
      track.type = ((raw_byte >> 7) & 0x1).zero? ? 'AUDIO' : 'NON-AUDIO'
      track.preemphasis = ((raw_byte >> 6) & 0x1) == 1
      # 13 zero bytes.
      @io.read(13)
      n = @io.read(1).unpack1('C')
      track.indices = []

      n.times do
        offset = @io.read(8).unpack1('Q>')
        index = @io.read(1).unpack1('C')
        # 3 zero bytes
        @io.read(3)
        track.indices << [offset, index]
      end

      @cuesheet_tracks << track
    end

    def parse_cuesheet
      raw = @io.read(128)
      catalog = raw.partition("\0").first
      @media_catalog_number = catalog unless catalog.empty?
      @lead_in = @io.read(8).unpack1('Q>')
      # First bit of this next byte is the CD? flag.
      @is_cd = ((@io.read(1).unpack1('C') >> 7) & 0x1) == 1
      # 258 bytes reserved. All bits must be set to zero.
      @io.read(258)
      @n_tracks = @io.read(1).unpack1('C')

      @n_tracks.times do
        parse_cuesheet_track
      end
    rescue StandardError => e
      raise FlacInfoReadError, "Could not parse METADATA_BLOCK_CUESHEET: #{e.message}"
    end

    def serialize(filename)
      data = build_block_header(@type, @block_size, @is_last)
      data + File.binread(filename, @block_size, @offset)
    end
  end

end

