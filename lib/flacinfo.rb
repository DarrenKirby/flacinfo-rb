# frozen_string_literal: true

# FlacInfo is free software. No warranty is provided and the author
# cannot accept responsibility for lost or damaged files.
#
# * Licence:: GPL2
# * Author:: Darren Kirby (mailto:darren@dragonbyte.ca)
# * Website:: https://github.com/DarrenKirby/flacinfo-rb
#
# More information
#
# The Flac spec has been made an official RFC:
# * https://datatracker.ietf.org/doc/rfc9639/
#  The original, simplified FLAC spec is at:
# * https://xiph.org/flac/old_format.html
# The Vorbis Comment spec is at:
# *http://www.xiph.org/vorbis/doc/v-comment.html

# :markup: markdown

require_relative 'flacinfo/version'
require_relative 'flacinfo/errors'
require_relative 'flacinfo/block_header'
require_relative 'flacinfo/block'
require_relative 'flacinfo/blocks'
require_relative 'flacinfo/stream'
require_relative 'flacinfo/meta_flac_printer'
require_relative 'flacinfo/deprecated'

FLAC_INFO_VERSION = '2.0.0'

# FlacInfo presents the public interface.
#
# STREAMINFO is the only block guaranteed to be present in the Flac file.
# The following 11 accessors will be present but return `nil` if the associated block is not present in the Flac file.
# All except for `tags` may be accessed using either the dot operator:
#
#    `FlacInfo.streaminfo.block_size => 34`
#
# Or using Hash syntax:
#
#    `FlacInfo.streaminfo['block_size'] => 34`
#
# All 'offset' and 'block_size' values do not include the block header regardless of the block type. All block headers
# are 4 bytes no matter the type, so if you need the offset including the header, subtract 4. If you need the size
# including the header, add 4.
class FlacInfo
  # Access to values extracted from the STREAMINFO block. The fields are:
  # * `offset` - The STREAMINFO block's offset from the beginning of the file (not including the block header).
  # * `block_size` - The size of the STREAMINFO block (not including the block header).
  # * `minimum_block` - The minimum block size (in samples) used in the stream.
  # * `maximum_block` - The maximum block size (in samples) used in the stream.
  # * `minimum_frame` - The minimum frame size (in bytes) used in the stream.
  # * `maximum_frame` - The maximum frame size (in bytes) used in the stream.
  # * `samplerate` - Sample rate in Hz.
  # * `channels` - The number of channels used in the stream.
  # * `bits_per_sample` - The number of bits per sample used in the stream.
  # * `total_samples` - The total number of samples in stream.
  # * `md5` - MD5 signature of the raw audio data frames.
  def streaminfo
    @flac.streaminfo
  end

  # Access to values extracted from the SEEKTABLE block. Fields are -
  # * `offset` - The SEEKTABLE block's offset from the beginning of the file (not including the block header).
  # * `block_size` - The size of the SEEKTABLE block (not including the block header).
  # * `seek_points` - The number of seek points in the block.
  # * `points` - A hash whose keys start at 0 and end at ('seek_points' - 1). Each `seektable.points[n]` hash key
  # contains an array whose (integer) values are -
  #     * `0` - Sample number of first sample in the target frame, or 0xFFFFFFFFFFFFFFFF for a placeholder point.
  #     * `1` - Offset (in bytes) from the first byte of the first frame header to the first byte of the target frame's
  # header.
  #     * `2` - Number of samples in the target frame.
  # Returns nil if SEEKTABLE block is not present.
  def seektable
    @flac.seektable
  end

  # Values extracted from the VORBIS_COMMENT block. Fields are:
  # * 'offset' - The VORBIS_COMMENT block's offset from the beginning of the file (not including the block header).
  # * 'block_size' - The size of the VORBIS_COMMENT block (not including the block header).
  # * 'vendor_tag' - Typically, this is the name/version of the encoding software.
  # * 'comment' - An array of the comment strings, ie: ["ARTIST=Miles Davis", ...].
  # * 'tags' - a hash of the 'comment' strings split into k: v pairs. Note that this data can be accessed directly
  # through the 'tags' accessor.
  # Returns nil if VORBIS_COMMENT block is not present.
  def vorbis_comment
    @flac.vorbis_comment
  end

  # Hash of each `comment` value separated into `key => value` pairs.
  def tags
    @flac.vorbis_comment.tags
  end

  # Values extracted from the APPLICATION block(s). Keys are:
  # * `offset` - The APPLICATION block's offset from the beginning of the file (not including the block header).
  # * `block_size` - The size of the APPLICATION block (not including the block header).
  # * `id`- Registered application ID, as a hex string. See http://flac.sourceforge.net/id.html
  # * `name`- Name of the registered application ID.
  #
  # 'application' returns the first APPLICATION block found directly, or nil if there are none.
  def application
    @flac.application
  end

  # 'applications' returns an array of all APPLICATION blocks found, empty if none present.
  def applications
    @flac.applications
  end

  # Values extracted from the PADDING block. Keys are:
  # 'offset'- The PADDING block's offset from the beginning of the file (not including the block header).
  # 'block_size'- The size of the PADDING block (not including the block header).
  #
  # 'padding' returns the first PADDING block directly, or nil if there are none.
  def padding
    @flac.padding
  end

  # 'paddings' returns an array of all PADDING blocks, empty if none present.
  def paddings
    @flac.paddings
  end

  # Values extracted from the CUESHEET block. Keys are:
  # 'offset'- The CUESHEET block's offset from the beginning of the file (not including the block header).
  # 'block_size'- The size of the CUESHEET block (not including the block header).
  # Returns nil if CUESHEET block is not present.
  def cuesheet
    @flac.cuesheet
  end

  # Values extracted from one or more PICTURE blocks. This hash always includes the key 'n' which is the number
  # of PICTURE blocks found, else '0'. For each block found there will be an integer key starting from 1. Each of these
  # is a hash which contains the keys:
  # * 'offset' - The PICTURE block's offset from the beginning of the file (not including the block header).
  # * 'block_size' - The size of the PICTURE block (not including the block header).
  # * 'type_int' - The picture type according to the ID3v2 APIC frame.
  # * 'type_string' - A text value representing the picture type.
  # * 'description_string' - A text description of the picture.
  # * 'mime_type' - The MIME type string. May be ' -->' to signify that the data part is a URL of the picture.
  # * 'colour_depth' - The colour depth of the picture in bits-per-pixel.
  # * 'n_colours' - For indexed-colour pictures (e.g. GIF), the number of colours used, or 0 for non-indexed pictures.
  # * 'width' - The width of the picture in pixels.
  # * 'height' - The height of the picture in pixels.
  # * 'raw_data_offset' - The raw picture data's offset from the beginning of the file.
  # * 'raw_data_length' - The length of the picture data in bytes.
  #
  # 'picture' returns the first PICTURE block found directly, or nil if there are none.
  def picture
    Deprecation.warn('FlacInfo#picture', 'FlacInfo#pictures')
    pictures.each_with_index.to_h { |p, i| [i + 1, p.to_h] }.merge('n' => pictures.size)
  end

  # 'pictures' returns an array of all PICTURE blocks found, empty if none present.
  def pictures
    @flac.pictures
  end

  # Values extracted from an APPLICATION block if it is type 0x41544348 (FlacFile). Fields are:
  # * 'description'- A brief text description of the contents.
  # * 'mime_type'- The Mime type of the contents.
  # * 'raw_data'- The contents. May be binary.
  def flac_file
    @flac.flac_file
  end

  # FlacInfo is the class for parsing Flac files.
  #
  #   FlacInfo.new(file)   -> FlacInfo instance
  #
  def initialize(filename)
    @filename = filename
    parse_flac_meta_blocks
  end

  # Pretty print tags hash.
  #
  # :call-seq:
  #   FlacInfo.print_tags   -> nil
  #
  # Raises FlacInfoError if METADATA_BLOCK_VORBIS_COMMENT is not present.
  #
  def print_vorbis_comment
    raise FlacInfo::Error, 'METADATA_BLOCK_VORBIS_COMMENT not present' if tags.nil?

    MetaFlacPrinter.new(@flac, $stdout, :vorbis_comment).print
    # @flac.vorbis_comment.each_pair { |key, val| puts "#{key}: #{val}" }
    nil
  end

  # Deprecated alias for print_vorbis_comment
  def print_tags
    Deprecation.warn('FlacInfo#print_tags', 'FlacInfo#print_vorbis_comment')
    print_vorbis_comment
  end

  # Pretty print streaminfo hash.
  #
  # :call-seq:
  #   FlacInfo.print_streaminfo   -> nil
  #
  def print_streaminfo
    MetaFlacPrinter.new(@flac, $stdout, :streaminfo).print
    nil
  end

  # Pretty print the seektable.
  #
  # :call-seq:
  #   FlacInfo.print_seektable   -> nil
  #
  # Raises FlacInfoError if METADATA_BLOCK_SEEKTABLE is not present.
  #
  def print_seektable
    raise FlacInfo::Error, 'METADATA_BLOCK_SEEKTABLE not present' if seektable.nil?

    MetaFlacPrinter.new(@flac, $stdout, :seektable).print
    nil
  end

  # Pretty print the cuesheet.
  #
  # :call-seq:
  #   FlacInfo.print_cuesheet   -> nil
  #
  # Raises FlacInfoError if METADATA_BLOCK_CUESHEET is not present.
  #
  def print_cuesheet
    raise FlacInfo::Error, 'METADATA_BLOCK_CUESHEET not present' if cuesheet.nil?

    MetaFlacPrinter.new(@flac, $stdout, :cuesheet).print
    nil
  end

  # Pretty print the picture block(s).
  #
  # :call-seq:
  #   FlacInfo.print_picture   -> nil
  #
  # Raises FlacInfoError if METADATA_BLOCK_PICTURE is not present.
  #
  def print_picture
    raise FlacInfo::Error, 'METADATA_BLOCK_PICTURE not present' if pictures.empty?

    MetaFlacPrinter.new(@flac, $stdout, :pictures).print
    nil
  end

  # This method produces output similar to 'metaflac --list'.
  #
  # :call-seq:
  #   FlacInfo.meta_flac ->   nil
  def meta_flac(target = $stdout)
    if target.is_a?(String)
      File.open(target, 'w') do |f|
        MetaFlacPrinter.new(@flac, f).print
      end
    else
      MetaFlacPrinter.new(@flac, target).print
    end
  end

  # Dumps the contents of flac_file['raw_data']
  #
  # :call-seq:
  #   FlacInfo.raw_data_dump()          -> nil
  #   FlacInfo.raw_data_dump(outfile)   -> nil
  #
  # If passed with 'outfile', the data will be written to a file with that name
  # otherwise it is written to the console (even if binary!). Raises FlacInfoError
  # if there is no Flac File data present.
  # TODO: allow for dumping any sort of APPLICATION block.
  def raw_data_dump(outfile = nil)
    raise FlacInfo::Error, 'Flac File data not present' if flac_file == {}

    if outfile.nil?
      puts @flac_file['raw_data']
    else
      f = if @flac_file['mime_type'] =~ /text/
            File.new(outfile, 'w')
          else
            File.new(outfile, 'wb')
          end
      f.write(@flac_file['raw_data'])
      f.close
    end
  end

  # Writes embedded images to a file
  #
  # :call-seq:
  #   FlacInfo.write_picture()                           -> nil
  #   FlacInfo.write_picture(:outfile=>"str")            -> nil
  #   FlacInfo.write_picture(:n=>int)                    -> nil
  #   FlacInfo.write_picture(:outfile=>"str", :n=>int)   -> nil
  #
  # If passed with ':outfile', the image will be written to a file with that name
  # otherwise it is written to the value of the 'album' tag if it exists, otherwise it
  # is written to 'flacimage'. All three of these will have a dot plus the relevant file
  # extension appended. The argument to ':n' is which image to write in case of multiples.
  # TODO: extract this logic into the Picture class.
  def write_picture(args = {})
    raise FlacInfo::Error, 'There is no METADATA_BLOCK_PICTURE' if pictures.nil?

    n = if args.key?(:n)
          args[:n]
        else
          0
        end

    #  "image/jpeg" => "jpeg"
    extension = @picture[n]['mime_type'].split('/')[1]

    outfile = if !args.key?(:outfile)
                if [nil, ''].include?(@tags['album'])
                  "flac_image#{n}.#{extension}"
                else
                  #  Try to use contents of "album" tag for the filename
                  "#{@tags['album']}#{n}.#{extension}"
                end
              else
                "#{args[:outfile]}.#{extension}"
              end

    in_p  = File.new(@filename, 'rb')
    out_p = File.new(outfile, 'wb')

    out_p.binmode #  For Windows folks...

    in_p.seek(@picture[n]['raw_data_offset'], IO::SEEK_SET)
    raw_data = in_p.read(@picture[n]['raw_data_length'])
    out_p.write(raw_data)

    in_p.close
    out_p.close

    nil
  end

  # Writes any changes to disk
  #
  # :call-seq:
  #   FlacInfo.write_file!             -> bool
  #   FlacInfo.write_file(filename)!   -> bool
  #
  # Returns true if write was successful, false otherwise. If the optional 'filename' is passed to the method, then the
  # flac will be written to that file. Otherwise, the original input file will be overwritten in-place.
  #
  def write_file(filename = nil)
    @flac.write_file_to_disk(filename)
    true
  end

  alias write_file! write_file

  # Returns true if @tags[tag] has a value, false otherwise.
  #
  # :call-seq:
  #   FlacInfo.hastag?(tag)   -> bool
  #
  def hastag?(tag)
    return false if tags.nil?

    @flac.vorbis_comment[tag] ? true : false
  end

  # Adds a new comment to the comment array
  #
  # :call-seq:
  #   FlacInfo.comment_add(str)   -> bool
  #
  # 'str' must be in the form 'name=value', or 'name=' if you want to
  # set an empty value for a particular tag. Returns 'true' if successful,
  # false otherwise.
  #
  def comment_add(str)
    if str !~ /\w=/ #  We accept 'name=' in case you want to leave the value empty
      raise FlacInfo::Error, "comments must be in the form 'name=value'"
    end

    # Find the existing block, or tell Stream to create one and return it
    block = @flac.vorbis_comment || @flac.create_comment_block

    # Tell the block to update itself
    block.add_comment(str)

    true
  end

  # Deletes a comment from the comment array
  #
  # :call-seq:
  #   FlacInfo.comment_del(str)   -> bool
  #
  # If 'str' is in the form 'name=value' only exact matches
  # will be deleted. If 'str' is in the form 'name' any and all
  # comments named 'name' will be deleted. Returns 'true' if a
  # comment was deleted, false otherwise. Remember to call
  # 'update!' to write changes to the file.
  #
  def comment_del(key)
    block = @flac.vorbis_comment

    # If there is no Vorbis block, there's nothing to delete!
    return false if block.nil?

    block.delete_comment(key)
    true
  end

  # Adds an APPLICATION block to the file.
  #
  # :call-seq:
  #   FlacInfo.add_application_block(app_id, payload)   -> bool
  #
  # 'app_id' is the 32-bit Registered application ID, as per
  # https://xiph.org/flac/id.html.
  # That said FlacInfo will allow any arbitrary 32-bit value for
  # this field, registered or not. 'payload' is a binary string
  # of the raw data to embed in the block.
  def add_application(app_id = 0, payload = ''.b)
    create_application_block(app_id, payload)
    true
  end

  # Adds a FlacFile APPLICATION block to the file.
  #
  # :call-seq:
  #   FlacInfo.add_flacfile_block(file)   -> bool
  #
  # 'FlacFile' is a specific, registered APPLICATION block that allows
  # for embedding of arbitrary files within the Flac. It has an ID of
  # 0x41544348 with ASCII rendition 'ATCH'. FlacFile has a very simple
  # header:
  # [1 byte]   Description length
  # [variable] Description (UTF-8)
  # [1 byte]   MIME type length
  # [variable] MIME type (UTF-8)
  # [variable] File contents
  # This method only requires a filename as argument. The header values
  # will be calculated internally.
  def add_flacfile(file)
    payload = Open.binread(file)
    create_application_block(0x41544348, payload)
    true
  end

  #--
  #  This cleans up the output when using FlacInfo in irb
  def inspect # :nodoc:
    blocks = @flac.blocks.map do |blk|
      "(#{blk.class::BLOCK_NAME} size=#{blk.block_size} offset=#{blk.offset})"
    end.join(' ')

    "#<#{self.class}:0x#{(object_id * 2).to_s(16)} #{blocks}>"
  end
  #++

  private

  #  This is where the 'real' parsing starts
  def parse_flac_meta_blocks
    @flac = Stream.new(@filename)
  end

end

