# frozen_string_literal: true

require_relative '../block'

class FlacInfo
  # This block is for storing various information that can be used in a cue sheet. It supports track
  # and index points, compatible with Red Book CD digital audio discs, as well as other CD-DA
  # metadata such as media catalogue number and track ISRCs. The CUESHEET block is especially useful
  # for backing up CD-DA discs, but it can be used as a general purpose cueing mechanism for
  # playback.
  class Cuesheet < Block
    attr_reader :media_catalog_number, :lead_in, :is_cd, :cuesheet_tracks

    FIELDS = %w[offset block_size media_catalog_number lead_in is_cd n_tracks
                cuesheet_tracks].freeze
    BLOCK_NAME = 'CUESHEET'

    Track = Struct.new(:offset, :track_number, :isrc, :type, :preemphasis, :indices) do
      def inspect
        "#<Track #{track_number} #{type} offset=#{offset} isrc=#{isrc.inspect} "\
          "preemphasis=#{preemphasis} indices=#{indices.size}>"
      end
    end
    TrackIndex = Struct.new(:offset, :index)

    def initialize(io, header)
      super(header)
      @cuesheet_tracks = []
      parse_cuesheet(io)
    end

    def n_tracks
      @cuesheet_tracks.size
    end

    def serialize(filename, last)
      build_block_header(@type, @block_size, last) + original_payload(filename)
    end

    private

    def parse_cuesheet(io)
      catalog = read_exact(io, 128, 'media catalog number').partition("\0").first
      @media_catalog_number = catalog.force_encoding(Encoding::US_ASCII) unless catalog.empty?
      @lead_in = read_exact(io, 8, 'lead-in').unpack1('Q>')
      @is_cd = read_exact(io, 1, 'CD flag').unpack1('C').anybits?(0x80)
      read_exact(io, 258, 'reserved bytes')
      read_exact(io, 1, 'track count').unpack1('C').times do
        @cuesheet_tracks << parse_track(io)
      end
    rescue FlacInfo::ReadError
      raise
    rescue StandardError => e
      raise FlacInfo::ReadError, "Could not parse METADATA_BLOCK_CUESHEET: #{e.message}"
    end

    # offset(8) number(1) isrc(12) flags(1) reserved(13) index count(1) = 36 bytes
    def parse_track(io)
      offset, number, isrc, flags, n_indices =
        read_exact(io, 36, 'cuesheet track').unpack('Q>Ca12Cx13C')
      isrc = isrc.delete("\0").empty? ? nil : isrc.force_encoding(Encoding::US_ASCII)
      indices = Array.new(n_indices) do
        idx_offset, idx_number = read_exact(io, 12, 'track index').unpack('Q>Cx3')
        TrackIndex.new(idx_offset, idx_number)
      end
      Track.new(offset, number, isrc, flags.anybits?(0x80) ? 'NON-AUDIO' : 'AUDIO',
                flags.anybits?(0x40), indices)
    end
  end
end
