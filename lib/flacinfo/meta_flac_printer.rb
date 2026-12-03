# This class formats the metadata blocks for use with 'meta_flac', as well as the individual 'print_<block type>'
# methods.
class MetaFlacPrinter
  attr_reader :flac, :io

  def initialize(flac, io, which = :all)
    @flac = flac
    @io = io
    @which = which
  end

  def print
    blocks =
      if @which == :all
        @flac.blocks
      else
        result = @flac.public_send(@which)
        result.is_a?(Array) ? result : [result]
      end

    blocks.each do |block|
      n = @flac.blocks.index(block)
      @block = block

      @io.puts "METADATA block ##{n}"
      @io.puts "  type: #{@block.type} (#{@block.block_name})"
      @io.puts "  is last: #{@block.is_last.zero? ? 'false' : 'true'}"

      case block.type
      when 0
        meta_stream
      when 1
        meta_pad
      when 2
        meta_app
      when 3
        meta_seek
      when 4
        meta_vorb
      when 5
        meta_cue
      when 6
        meta_pict
      else
        @io.puts "  length: #{@block.block_size}"
      end
    end
    nil
  end

  def meta_stream
    @io.puts "  length: #{@block.block_size}"
    @io.puts "  minimum block size: #{@block.minimum_block} samples"
    @io.puts "  maximum block size: #{@block.maximum_block} samples"
    @io.puts "  minimum frame size: #{@block.minimum_frame} bytes"
    @io.puts "  maximum frame size: #{@block.maximum_frame} bytes"
    @io.puts "  sample rate: #{@block.samplerate} Hz"
    @io.puts "  channels: #{@block.channels}"
    @io.puts "  bits per sample: #{@block.bits_per_sample}"
    @io.puts "  total samples: #{@block.total_samples}"
    @io.puts "  MD5 signature: #{@block.md5}"
  end

  def meta_pad
    @io.puts "  length: #{@block.block_size}"
  end

  def meta_app
    @io.puts "  length: #{@block.block_size}"
    @io.puts "  id: #{@block.id}"
    @io.puts "  application name: #{@block.name}"
    if @block.id == '41544348'
      @io.puts "    description: #{@block.flac_file['description']}"
      @io.puts "    mime type: #{@block.flac_file['mime_type']}"
      #  Don't want to dump binary data
      if @block.flac_file['mime_type'] =~ /text/
        @io.puts '    raw data:'
        @io.puts @block.flac_file['raw_data']
      else
        @io.puts "'Flac File' data may be binary. Use 'raw_data_dump' to see it"
      end
    else
      @io.puts '    raw data'
      @io.puts @block.raw_data
    end
  end

  def meta_seek
    @io.puts "  length: #{@block.block_size}"
    @io.puts "  seek points: #{@block.seek_points}"
    n = 0
    points = @block.points
    @block.seek_points.times do
      @io.print "    point #{n}: sample number: #{points[n][0]}, "
      @io.print "stream offset: #{points[n][1]}, "
      @io.print "frame samples: #{points[n][2]}\n"
      n += 1
    end
  end

  def meta_vorb
    @io.puts "  length: #{@block.block_size}"
    @io.puts "  vendor string: #{@block.vendor_tag}"
    @io.puts "  comments: #{@block.comment.size}"
    n = 0
    @block.comment.each do |v|
      @io.puts "    comment[#{n}]: #{v}"
      n += 1
    end
  end

  def meta_cue
    @io.puts "  length: #{@block.block_size}"
    @io.puts "  media catalog number: #{@block.media_catalog_number}"
    @io.puts "  lead in: #{@block.lead_in}"
    @io.puts "  is CD: #{@block.is_cd}"
    @io.puts "  number of tracks: #{@block.cuesheet_tracks.size}"
    @block.cuesheet_tracks.each_with_index do |ct, i|
      @io.puts "    track[#{i}]"
      @io.puts "      offset: #{ct.offset}"
      @io.puts "      number: #{ct.track_number}"
      @io.puts "      ISRC: #{ct.isrc}"
      @io.puts "      type: #{ct.type}"
      @io.puts "      pre-emphasis: #{ct.preemphasis}"
      @io.puts "      number of index.points: #{ct.indices.size}"
      ct.indices.each_with_index do |idx, j|
        @io.puts "        index[#{j}]"
        @io.puts "          offset: #{idx[0]}"
        @io.puts "          number: #{idx[1]}"
      end
    end
  end

  def meta_pict
    @io.puts "  length: #{@block.block_size}"
    @io.puts "  type: #{@block.type_int} => #{@block.type_string}"
    @io.puts "  mimetype: #{@block.mime_type}"
    @io.puts "  description: #{@block.description_string}"
    @io.puts "  image width: #{@block.width}"
    @io.puts "  image height: #{@block.height}"
    @io.puts "  colour depth: #{@block.colour_depth}"
    @io.puts "  number of colours: #{@block.n_colours}"
    @io.puts "  image size: #{@block.raw_data_length} bytes"
  end
end
