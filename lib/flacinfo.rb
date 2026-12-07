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
# - https://datatracker.ietf.org/doc/rfc9639/
#  The original, simplified FLAC spec is at:
# - https://xiph.org/flac/old_format.html
# The Vorbis Comment spec is at:
# - http://www.xiph.org/vorbis/doc/v-comment.html

require_relative 'flacinfo/version'
require_relative 'flacinfo/errors'
require_relative 'flacinfo/block_header'
require_relative 'flacinfo/block'
require_relative 'flacinfo/blocks'
require_relative 'flacinfo/stream'
require_relative 'flacinfo/meta_flac_printer'
require_relative 'flacinfo/deprecated'
require_relative 'flacinfo/tags'

# The current version of the FlacInfo library.
FLAC_INFO_VERSION = '2.0.0'

# Class FlacInfo represents the public interface.
class FlacInfo
  # :section: Accessor methods
  # These methods return objects which hold the internal state of the various metadata blocks which are currently
  # present. On instantiation, they will model the blocks present in the loaded and parsed flac file. However, if any
  # mutating methods are called, they will automatically return the updated, internal values. The attributes that are
  # present depend on the block type, but `offset` and `block_size` are present for all block types. These accessor
  # methods are read-only. Changes may be made using special mutating methods or via the `tags` interface in the case of
  # VORBIS_COMMENT block type. These methods are all documented below.
  #
  # These attributes may be accessed using either 'dot' syntax:
  #
  #    `streaminfo.block_size => 34`
  #
  # Or using Hash syntax:
  #
  #    `streaminfo['block_size'] => 34`
  #
  # The block objects all implement `to_h`, `each`, `each_pair`, and include the Enumerable module.
  #
  # All `offset` and `block_size` values do not include the block header regardless of the block type. All block headers
  # are 4 bytes no matter the type, so if you need the offset including the header, subtract 4. If you need the size
  # including the header, add 4.

  # Access to values extracted from the STREAMINFO block. The fields are:
  #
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

  # Access to values extracted from the SEEKTABLE block. Fields are:
  #
  # * `offset` - The SEEKTABLE block's offset from the beginning of the file (not including the block header).
  # * `block_size` - The size of the SEEKTABLE block (not including the block header).
  # * `seek_points` - The number of seek points in the block.
  # * `points` - An array whose indices start at 0 and end at ('seek_points' - 1). Each `seektable.points[n]` array
  #              member contains a struct containing (integer) values:
  #     * `sample_number` - Sample number of first sample in the target frame, or 0xFFFFFFFFFFFFFFFF for a placeholder
  #                         point.
  #     * `offset` - Offset (in bytes) from the first byte of the first frame header to the first byte of the target
  #                  frame's header.
  #     * `frame_samples` - Number of samples in the target frame.
  # Returns nil if SEEKTABLE block is not present.
  def seektable
    @flac.seektable
  end

  # Values extracted from the VORBIS_COMMENT block. Fields are:
  #
  # * `offset` - The VORBIS_COMMENT block's offset from the beginning of the file (not including the block header).
  # * `block_size` - The size of the VORBIS_COMMENT block (not including the block header).
  # * `vendor_tag` - Typically, this is the name/version of the encoding software.
  # * `comment` - An array of the comment strings, ie: `["ARTIST=Miles Davis", ...]`.
  # Returns nil if VORBIS_COMMENT block is not present.
  def vorbis_comment
    @flac.vorbis_comment
  end

  # Values extracted from the APPLICATION block(s). Fields are:
  #
  # * `offset` - The APPLICATION block's offset from the beginning of the file (not including the block header).
  # * `block_size` - The size of the APPLICATION block (not including the block header).
  # * `id` - Registered application ID, as a hex string. See http://flac.sourceforge.net/id.html
  # * `name` - Name of the registered application ID.
  #
  # `application` returns the first APPLICATION block found directly, or nil if there are none.
  def application
    @flac.application
  end

  # `applications` returns an array of all APPLICATION blocks found, empty if none present.
  def applications
    @flac.applications
  end

  # Values extracted from the PADDING block. Fields are:
  #
  # `offset`- The PADDING block's offset from the beginning of the file (not including the block header).
  # `block_size` - The size of the PADDING block (not including the block header).
  #
  # `padding` returns the first PADDING block directly, or nil if there are none.
  def padding
    @flac.padding
  end

  # `paddings` returns an array of all PADDING blocks, empty if none present.
  def paddings
    @flac.paddings
  end

  # Values extracted from the CUESHEET block. Fields are:
  #
  # * `offset` - The CUESHEET block's offset from the beginning of the file (not including the block header).
  # * `block_size` - The size of the CUESHEET block (not including the block header).
  # * `media_catalog_number` - Media catalogue number, in ASCII printable characters 0x20-0x7e. May be nil.
  # * `lead_in` - The number of lead-in samples. This field has meaning only for CD-DA cuesheets. For other uses it should
  #             be 0.
  # * `is_cd` - 1 if the CUESHEET corresponds to a Compact Disc, else 0.
  # * `n_tracks` - The number of tracks.
  # * `cuesheet_tracks` - One or more tracks. Each track is stored as a struct with the fields:
  #     * `offset` - Track offset in samples, relative to the beginning of the FLAC audio stream.
  #     * `track_number` - Track number.
  #     * `isrc` - Track ISRC. This is a 12-digit alphanumeric code. See https://isrc.ifpi.org/.
  #     * `type` - The track type: 0 for audio, 1 for non-audio.
  #     * `preemphasis` - The pre-emphasis flag: 0 for no pre-emphasis, 1 for pre-emphasis.
  #     * `indices` - An array of structs that contain track index points. Each of these structs contains the fields:
  #         * `offset` - Offset in samples, relative to the track offset, of the index point.
  #         * `index` - The index point number. Index numbers must be unique within a track.
  # Returns nil if CUESHEET block is not present.
  def cuesheet
    @flac.cuesheet
  end

  # Values extracted from one or more PICTURE blocks. The attributes are:
  #
  # * `offset` - The PICTURE block's offset from the beginning of the file (not including the block header).
  # * `block_size` - The size of the PICTURE block (not including the block header).
  # * `type_int` - The picture type according to the ID3v2 APIC frame.
  # * `type_string` - A text value representing the picture type.
  # * `description_string` - A text description of the picture.
  # * `mime_type` - The MIME type string. May be ` -->` to signify that the data part is a URL of the picture.
  # * `colour_depth` - The colour depth of the picture in bits-per-pixel.
  # * `n_colours` - For indexed-colour pictures (e.g. GIF), the number of colours used, or 0 for non-indexed pictures.
  # * `width` - The width of the picture in pixels.
  # * `height` - The height of the picture in pixels.
  # * `raw_data_offset` - The raw picture data's offset from the beginning of the file.
  # * `raw_data_length` - The length of the picture data in bytes.

  # `picture` returns the first PICTURE block directly, or nil if there are none.
  def picture
    @flac.picture
  end

  # `pictures` returns an array of all PICTURE blocks found, empty if none present.
  def pictures
    @flac.pictures
  end

  # Values extracted from an APPLICATION block if it is type 0x41544348 (FlacFile).
  # Fields are:
  #
  # * `description` - A brief text description of the contents.
  # * `mime_type` - The Mime type of the contents.
  # * `raw_data` - The contents. May be binary.
  def flac_file
    @flac.flac_file
  end

  # Query whether the file has structural changes.
  #
  # :call-seq:
  #   print_streaminfo   -> bool
  def dirty?
    @flac.dirty?
  end

  # Return the PATH of the parsed flac file.
  #
  # :call-seq:
  #   print_streaminfo   -> string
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

  # :section: Tags

  # TODO: document the tags interface
  def tags
    @tags ||= Tags.new(self)
  end

  def ensure_vorbis_comment # :nodoc:
    @flac.vorbis_comment || @flac.create_comment_block
  end

  # :section: Printers
  # These methods pretty print metadata blocks individually, or collectively via `meta_flac`. They mimic the output of
  # `metaflac --list`, but do not reproduce it exactly. They are intended for quick inspection only, and the output of
  # these methods should not be considered stable or fixed.

  # Pretty print VORBIS_COMMENT block
  #
  # :call-seq:
  #   print_tags   -> nil
  #
  # Raises FlacInfo::Error if VORBIS_COMMENT block is not present.
  def print_vorbis_comment
    raise Error, 'METADATA_BLOCK_VORBIS_COMMENT not present' if vorbis_comment.nil?

    MetaFlacPrinter.new(@flac, $stdout, :vorbis_comment).print
    nil
  end

  # Pretty print STREAMINFO block.
  #
  # :call-seq:
  #   print_streaminfo   -> nil
  # Raises FlacInfo::Error if STREAMINFO block is not present.
  def print_streaminfo
    # We've already explicitly checked for STREAMINFO presence, so no guard.
    MetaFlacPrinter.new(@flac, $stdout, :streaminfo).print
    nil
  end

  # Pretty print SEEKTABLE block.
  #
  # :call-seq:
  #   print_seektable   -> nil
  #
  # Raises FlacInfoError if SEEKTABLE block is not present.
  #
  def print_seektable
    raise Error, 'METADATA_BLOCK_SEEKTABLE not present' if seektable.nil?

    MetaFlacPrinter.new(@flac, $stdout, :seektable).print
    nil
  end

  # Pretty print CUESHEET block.
  #
  # :call-seq:
  #   print_cuesheet   -> nil
  #
  # Raises FlacInfo::Error if CUESHEET block is not present.
  def print_cuesheet
    raise Error, 'METADATA_BLOCK_CUESHEET not present' if cuesheet.nil?

    MetaFlacPrinter.new(@flac, $stdout, :cuesheet).print
    nil
  end

  # Pretty print the picture block(s).
  #
  # :call-seq:
  #   print_picture   -> nil
  #
  # Raises FlacInfoError if PICTURE block is not present.
  def print_picture
    raise Error, 'METADATA_BLOCK_PICTURE not present' if pictures.empty?

    MetaFlacPrinter.new(@flac, $stdout, :pictures).print
    nil
  end

  # Pretty print all METADATA blocks. This is similar to `metaflac --list`.
  #
  # :call-seq:
  #   meta_flac         -> nil
  #   meta_flac(target) -> nil
  #
  # With no arguments, pretty-print all METADATA blocks present to STDOUT. If an optional +target+ argument is passed,
  # the output will be written to a file of that name.
  def meta_flac(target = $stdout)
    if target.is_a?(String)
      File.open(target, 'w') do |f|
        MetaFlacPrinter.new(@flac, f).print
      end
    else
      MetaFlacPrinter.new(@flac, target).print
    end
  end

  # :section: Writers
  # These two methods extract and write raw data from PICTURE and APPLICATION blocks to disk.

  # Writes an embedded image to a file
  #
  # :call-seq:
  #   write_picture()                         -> String
  #   write_picture(outfile: "str")           -> String
  #   write_picture(n: int)                   -> String
  #   write_picture(outfile: "str", n: int)   -> String
  #
  # The arguments are keywords, in any order. The old hash-rocket spelling (<tt>:outfile => "str", :n => 1</tt>) is the
  # same thing. An unknown keyword raises ArgumentError. A Hash held in a variable must be splatted
  # (<tt>write_picture(**opts)</tt>); passing it as a single positional argument raises ArgumentError.
  #
  # `n` is the index of the image to write, counting from 0 in the same order as #pictures. It defaults to 0.
  #
  # The file name is chosen as follows:
  # * `outfile`, if given
  # * otherwise the value of the 'album' tag (any capitalization) followed by `n`, for example "Kind of Blue0"
  # * otherwise "flac_image" followed by `n`, for example "flac_image0"
  #
  # A dot and the file extension are then appended. The extension always comes from the embedded image's MIME type
  # (image/jpeg gives ".jpeg", image/svg`xml gives ".svg"), never from `outfile`, so <tt>outfile: "cover.png"</tt> for a
  # JPEG writes "cover.png.jpeg". Characters in the album tag that are unsafe in a file name (path separators and
  # control characters) are replaced with "_".
  #
  # Returns the name of the file written. Raises FlacInfo::Error if the file has no pictures, if `n` does not refer to
  # one, or if the picture is a link to an image (MIME type "-->") rather than image data.
  def write_picture(outfile: nil, n: 0)
    @flac.write_picture(n, outfile)
  end

  # TODO
  def write_application(dest, index = 0)
    raise NotImplementedError
  end

  # :section: Mutating methods
  # These methods edit, add, or delete metadata blocks such that the file must be saved or re-written via `write_file`
  # to be persistent. That said, the result of these calls is propagated immediately via the internal state, such that
  # further calls to inspection methods do indicate the changes. Use `dirty?` to determine if the internal state differs
  # from the originally loaded file.

  # Add a PADDING block
  #
  # :call-seq:
  #   add_padding()                    -> Padding
  #   add_padding(size: int)           -> Padding
  #
  # With no arguments, a PADDING block of size 4096 bytes is appended to the end of the metadata blocks. The method also
  # takes an optional `size` argument to specify the size of the PADDING block to construct. Note that the `size`
  # argument must be between 0 and 16777215 or a FlacInfo::Error exception will be raised.
  def add_padding(size = 4096)
    @flac.add_padding(size)
  end

  # Delete a PADDING block
  #
  # :call-seq:
  #   delete_padding()                    -> Padding
  #   delete_padding(index: int)          -> Padding
  #
  # With no arguments, the first PADDING block is deleted from the block array. An optional `index` argument may be
  # passed to indicate which PADDING block to delete in case of multiples.
  def delete_padding(index = 0)
    @flac.delete_padding(index)
  end

  def resize_padding(index = 0, size = 4096)
    @flac.resize_padding(index, size)
  end

  # TODO
  def add_picture
    raise NotImplementedError
  end

  # Delete a PICTURE block
  #
  # :call-seq:
  #   delete_picture()                    -> Picture
  #   delete_picture(index: int)          -> Picture
  #
  # With no arguments, the first PICTURE block is deleted from the block array. An optional `index` argument may be
  # passed to indicate which PICTURE block to delete in case of multiples. Raises FlacInfo::Error if a PICTURE block is
  # not present, or if the `index` argument is out of bounds.
  def delete_picture(index = 0)
    @flac.delete_picture(index)
  end

  # Add an APPLICATION block to the file.
  #
  # :call-seq:
  #   add_application_block(app_id, payload)   -> bool
  #
  # `app_id` is the 32-bit registered application ID, as per https://xiph.org/flac/id.html. That said, FlacInfo will
  # allow any arbitrary 32-bit value for this field, registered or not. `payload` is a binary string of the raw data to
  # embed in the block. Note that registered application IDs may specify their own headers in a specific format, and
  # these specifications are not known to FlacInfo. Anything passed via `payload` will be added to the block as-is, so
  # only use this method if you know what you are doing. If you just want to embed an arbitrary file to the flac file,
  # use `add_flacfile`, which will build the proper header for you.
  def add_application(app_id = 0, payload = ''.b)
    @flac.create_application_block(app_id, payload)
    true
  end

  # Add a FlacFile APPLICATION block to the file.
  #
  # :call-seq:
  #   FlacInfo.add_flacfile(file, description, mime_type)   -> bool
  #
  # 'FlacFile' is a specific, registered APPLICATION block that allows for embedding of arbitrary files within the Flac.
  # It has an ID of 0x41544348 with ASCII rendition 'ATCH'. FlacFile has a very simple header:
  # * [1 byte]   Description length
  # * [variable] Description (UTF-8)
  # * [1 byte]   MIME type length
  # * [variable] MIME type (UTF-8)
  # * [variable] File contents
  #
  # This method only requires 3 arguments: `file` is the path of the file to embed. `description` is a plain-text
  # description of the file contents, and `mime_type` is the mime type of the embedded file. The header will be
  # generated automatically, and prepended to the file payload.
  #
  # The `mime_type` argument is not verified for correctness, and is typically used by some applications as a 'hint' as
  # to the file contents. If you're not sure what to use here, some common mime types are:
  #
  # * `text/html` - HTML page.
  # * `text/plain` - Plain text.
  # * `application/json` - JSON data.
  # * `image/jpeg` - JPEG image.
  # * `application/pdf` - PDF document.
  # * `application/zip` - ZIP archive.
  # * `application/octet-stream` - unknown or generic binary data.
  def add_flacfile(file)
    payload = File.binread(file)
    @flac.create_application_block(0x41544348, payload)
    true
  end

  def delete_application
    raise NotImplementedError
  end

  # Write changes to disk
  #
  # :call-seq:
  #   write_file             -> bool or WriteError
  #   write_file(filename)   -> bool or WriteError
  #
  # Returns true if the write was successful, otherwise raises FlacInfo:WriteError. If the optional `filename` is passed
  # to the method, then the flac will be written to that file. Otherwise, the original input file will be overwritten
  # in-place, by first writing to a tmpfile to ensure the operation succeeds, then moving the tmpfile to the original
  # file's path.
  def write_file(filename = nil)
    @flac.write_file_to_disk(filename)
    true
  end

  # :section: Deprecated methods
  # The following methods are deprecated and will be removed in any 3.0.0 release of FlacInfo-rb. Using these methods
  # will result in a deprecation warning being printed, which will point to the preferred method to use instead. To
  # discourage their use, these methods do not have RDoc documentation as the rest of the API methods do.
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

  def update! # :nodoc:
    Deprecation.warn('FlacInfo#update!', 'FlacInfo#write_file')
    @flac.write_file(path)
  end

  # Dumps the contents of flac_file['raw_data']
  #
  # :call-seq:
  #   FlacInfo.raw_data_dump()          -> nil
  #   FlacInfo.raw_data_dump(outfile)   -> nil
  #
  # If passed with `outfile`, the data will be written to a file with that name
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

  #--
  #  This cleans up the output when using FlacInfo in irb
  def inspect # :nodoc:
    blocks = @flac.blocks.map do |blk|
      "(#{blk.block_name} size=#{blk.block_size} offset=#{blk.offset})"
    end.join(' ')

    "#<#{self.class}:0x#{(object_id * 2).to_s(16)} #{blocks}>"
  end

  private

  #  This is the driver for the flac file parser.
  def parse_flac_meta_blocks
    @flac = Stream.new(@filename)

    # Validate that STREAMINFO block is 34 bytes
    raise ReadError, "Invalid STREAMINFO block size: #{block_size}" if @flac.streaminfo.block_size != 34
    # Validate STREAMINFO block is in first position
    raise ReadError, 'Invalid STREAMINFO block is not in first position' if @flac.streaminfo.offset != 8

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

    raise ReadError, 'Multiple STREAMINFO blocks found' if n_streaminfo > 1
    raise ReadError, 'Multiple VORBIS_COMMENT blocks found' if n_comments > 1
    raise ReadError, 'Multiple SEEKTABLE blocks found' if n_seektable > 1
  end
end
