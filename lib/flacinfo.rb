# frozen_string_literal: true

# FlacInfo is free software. No warranty is provided and the author cannot accept responsibility for lost or damaged
# files.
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
require_relative 'flacinfo/tags'

FLAC_INFO_VERSION = '2.0.0'

# Class FlacInfo represents the public interface.
class FlacInfo
  ##### Accessor methods - These methods return data structures which hold the internal state of the various metadata
  # blocks which are currently present. On instantiation, they will model the blocks present in the loaded file.
  # However, if any mutating methods are called, they will automatically return the updated, internal values.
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

  # TODO: document the tags interface
  def tags
    @tags ||= Tags.new(self)
  end

  # :nodoc: For Tags only.
  def ensure_vorbis_comment
    @flac.vorbis_comment || @flac.create_comment_block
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

  # TODO: stale docs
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
  ##### End accessor methods

  # A simple flag which gets set when any metadata blocks are modified or deleted.
  def dirty?
    @flac.dirty?
  end

  # Returns the PATH of the parsed flac file.
  def path
    @flac.path
  end

  # FlacInfo is the class for parsing Flac files.
  #
  #   FlacInfo.new(file)   -> FlacInfo instance
  #
  def initialize(filename)
    @filename = filename
    parse_flac_meta_blocks
  end

  ##### Printers - These methods pretty print metadata blocks individually, or collectively via `meta_flac`. They mimic
  # the output of `metaflac --list`, but do not reproduce it exactly. They are intended for quick inspection only, and
  # the output of these methods should not be considered stable or fixed.

  # Pretty print tags hash.
  #
  # :call-seq:
  #   FlacInfo.print_tags   -> nil
  #
  # Raises FlacInfoError if METADATA_BLOCK_VORBIS_COMMENT is not present.
  #
  def print_vorbis_comment
    raise Error, 'METADATA_BLOCK_VORBIS_COMMENT not present' if vorbis_comment.nil?

    MetaFlacPrinter.new(@flac, $stdout, :vorbis_comment).print
    nil
  end

  # Pretty print streaminfo hash.
  #
  # :call-seq:
  #   FlacInfo.print_streaminfo   -> nil
  #
  def print_streaminfo
    # We've already explicitly checked for STREAMINFO presence.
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
    raise Error, 'METADATA_BLOCK_SEEKTABLE not present' if seektable.nil?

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
    raise Error, 'METADATA_BLOCK_CUESHEET not present' if cuesheet.nil?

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
    raise Error, 'METADATA_BLOCK_PICTURE not present' if pictures.empty?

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

  ##### Writers - These two methods extract and write raw data from PICTURE and APPLICATION blocks to disk.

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
    raise Error, 'There is no METADATA_BLOCK_PICTURE' if pictures.nil?

    n = if args.key?(:n)
          args[:n]
        else
          0
        end

    #  "image/jpeg" => "jpeg"
    extension = @flac.pictures[n]['mime_type'].split('/')[1]

    outfile = if !args.key?(:outfile)
                if [nil, ''].include?(tags['album'])
                  "flac_image#{n}.#{extension}"
                else
                  #  Try to use contents of "album" tag for the filename
                  "#{tags['album']}#{n}.#{extension}"
                end
              else
                "#{args[:outfile]}.#{extension}"
              end

    in_p  = File.new(@filename, 'rb')
    out_p = File.new(outfile, 'wb')

    out_p.binmode #  For Windows folks...

    in_p.seek(@flac.pictures[n]['raw_data_offset'], IO::SEEK_SET)
    raw_data = in_p.read(@flac.pictures[n]['raw_data_length'])
    out_p.write(raw_data)

    in_p.close
    out_p.close

    nil
  end

  def write_application(dest, index = 0)
    raise NotImplementedError
  end

  ##### Mutating methods - These methods edit, add, or delete metadata blocks such that the file must be saved or
  # re-written via write_file to be persistent. That said, the result of these calls is propagated immediately via the
  # internal state, such that further calls to inspection methods do indicate the changes.

  def add_padding(size = 4096)
    raise Error 'Size must be between 0 and 16777215' if size.negative? || size > 0xFFFFFF

    @flac.add_padding(size)
  end

  def delete_padding(index = 0)
    @flac.delete_padding(index)
  end

  def resize_padding(index = 0, size = 4096)
    raise NotImplementedError
  end

  def add_picture
    raise NotImplementedError
  end

  def delete_picture
    raise NotImplementedError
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
    @flac.create_application_block(app_id, payload)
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
    payload = File.binread(file)
    @flac.create_application_block(0x41544348, payload)
    true
  end

  def delete_application
    raise NotImplementedError
  end

  # Writes any changes to disk
  #
  # :call-seq:
  #   FlacInfo.write_file             -> bool
  #   FlacInfo.write_file(filename)   -> bool
  #
  # Returns true if write was successful, false otherwise. If the optional 'filename' is passed to the method, then the
  # flac will be written to that file. Otherwise, the original input file will be overwritten in-place.
  #
  def write_file(filename = nil)
    @flac.write_file_to_disk(filename)
    true
  end

  ##### Deprecated methods - The following methods are deprecated and will be removed in any 3.0.0 release of
  # FlacInfo-rb. Using these methods will result in a deprecation warning being printed, which will point to the
  # preferred method to use instead. To discourage their use, these methods do not have RDoc documentation as the rest
  # of the API methods do.
  def hastag?(name) # :nodoc:
    Deprecation.warn('FlacInfo#hastag?', 'FlacInfo#tags.key?')
    tags.key?(name)
  end

  def comment_add(str) # :nodoc:
    Deprecation.warn('FlacInfo#comment_add', 'FlacInfo#tags.add')
    name, sep, value = str.to_s.partition('=')          # splits on the FIRST '='
    raise FlacInfoError, 'comment must be NAME=VALUE' if sep.empty?

    tags.add(name, value)                               # "K=" gives value ""
    true
  end

  def comment_del(str) # :nodoc:
    Deprecation.warn('FlacInfo#comment_del', 'FlacInfo#tags.delete')
    name, sep, value = str.to_s.partition('=')
    removed = sep.empty? ? tags.delete(name) : tags.delete(name, value)
    !removed.empty?
  end

  # Deprecated alias for print_vorbis_comment
  def print_tags # :nodoc:
    Deprecation.warn('FlacInfo#print_tags', 'FlacInfo#print_vorbis_comment')
    print_vorbis_comment
  end

  def picture # :nodoc:
    Deprecation.warn('FlacInfo#picture', 'FlacInfo#pictures')
    pictures.each_with_index.to_h { |p, i| [i + 1, p.to_h] }.merge('n' => pictures.size)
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
  # TODO: deprecate this method, create method for dumping any sort of APPLICATION block data.
  def raw_data_dump(outfile = nil) # :nodoc:
    Deprecation.warn('FlacInfo#raw_data_dump', 'FlacInfo#write_application')
    raise Error, 'Flac File data not present' if flac_file == {}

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
  ##### End deprecated methods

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

  #  This is the driver for the flac file parser.
  def parse_flac_meta_blocks
    @flac = Stream.new(@filename)

    # Validate that STREAMINFO block is 34 bytes
    raise ReadError "Invalid STREAMINFO block size: #{block_size}" if @flac.streaminfo.block_size != 34
    # Validate STREAMINFO block is in first position
    raise ReadError 'Invalid STREAMINFO block is not in first position' if @flac.streaminfo.offset != 8

    # Validate number of blocks by type
    #
    # The Flac spec explicitly states that there may be only one of STREAMINFO, SEEKTABLE or VORBIS_COMMENT. It further
    # states that there may be multiple PADDING, PICTURE, or APPLICATION blocks. The spec seems to not have an opinion
    # on the number of CUESHEET blocks, so we permissively allow multiples.
    n_streaminfo = 0
    n_comments   = 0
    n_seektable  = 0
    @flac.blocks.each do |block|
      n_streaminfo += 1 if block.is_a?(Streaminfo)
      n_comments   += 1 if block.is_a?(VorbisComment)
      n_seektable  += 1 if block.is_a?(Seektable)
    end

    raise ReadError 'Multiple STREAMINFO blocks found' if n_streaminfo > 1
    raise ReadError 'Multiple VORBIS_COMMENT blocks found' if n_comments > 1
    raise ReadError 'Multiple SEEKTABLE blocks found' if n_seektable > 1
  end
end
