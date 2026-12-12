# frozen_string_literal: true

# This class formats the metadata blocks for use with 'meta_flac', as well as the individual
# 'print_<block type>' methods.
class MetaFlacPrinter
  attr_reader :flac, :io

  def initialize(flac, io, which = :all)
    @flac = flac
    @io = io
    @which = which
  end

  def print
    all = @flac.blocks
    selected_blocks(all).each do |block|
      @block = block
      number = all.index { |b| b.equal?(block) }
      last = number == all.size - 1

      @io.puts "METADATA block ##{number}"
      @io.puts "  type: #{@block.type} (#{@block.block_name})"
      @io.puts "  is last: #{last}"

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
        @io.puts '    raw data (preview):'
        @io.puts @block.preview
      else
        @io.puts "'Flac File' data may be binary. Use 'write_application' to see it"
      end
    else
      @io.puts '    raw data'
      @io.puts @block.raw_data
    end
  end

  def meta_seek
    @io.puts "  length: #{@block.block_size}"
    @io.puts "  seek points: #{@block.seek_points}"
    @block.points.each_with_index do |p, i|
      if p.placeholder?
        @io.puts "    point #{i}: PLACEHOLDER"
      else
        @io.puts "    point #{i}: sample number: #{p.sample_number}, stream offset: #{p.offset}, " \
                 "frame samples: #{p.frame_samples}"
      end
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
    @io.puts "  number of tracks: #{@block.n_tracks}"
    @block.cuesheet_tracks.each_with_index do |ct, i|
      @io.puts "    track[#{i}]"
      @io.puts "      offset: #{ct.offset}"
      @io.puts "      number: #{ct.track_number}"
      @io.puts "      ISRC: #{ct.isrc}"
      @io.puts "      type: #{ct.type}"
      @io.puts "      pre-emphasis: #{ct.preemphasis}"
      @io.puts "      number of index points: #{ct.indices.size}"
      ct.indices.each_with_index do |idx, j|
        @io.puts "        index[#{j}]"
        @io.puts "          offset: #{idx.offset}"
        @io.puts "          number: #{idx.index}"
      end
    end
  end

  def meta_pict
    # The metaflac binary prints a full hexdump for the embedded image data, but I think that's a
    # bit overkill for quick introspection, so we just print the image metadata.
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

  private

  def selected_blocks(all)
    return all if @which == :all

    result = @flac.public_send(@which)
    # Not Array(result): Block includes Enumerable, so Array(block) turns it into [field, value]
    # pairs.
    blocks = result.is_a?(Array) ? result : [result]
    blocks = blocks.compact
    raise FlacInfo::Error, "There is no #{@which} block to print" if blocks.empty?

    blocks
  end
end
