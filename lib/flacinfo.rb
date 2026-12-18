# frozen_string_literal: true

# FlacInfo is free software. No warranty is provided and the author cannot accept responsibility for
# lost or damaged files.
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
  # These methods return objects which hold the internal state of the various metadata blocks which
  # are currently present. On instantiation, they will model the blocks present in the loaded and
  # parsed flac file. However, if any mutating methods are called, they will automatically return
  # the updated, internal values. The attributes that are present depend on the block type, but
  # `offset` and `block_size` are present for all block types. These accessor methods are read-only.
  # Changes may be made using special mutating methods or via the `tags` interface in the case of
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
  # All `offset` and `block_size` values do not include the block header regardless of the block
  # type. All block headers are 4 bytes no matter the type, so if you need the offset including the
  # header, subtract 4. If you need the size including the header, add 4.

  # Access to values extracted from the STREAMINFO block. The fields are:
  #
  # * `offset` - The STREAMINFO block's offset from the beginning of the file (not including the
  #              block header).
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
  # * `offset` - The SEEKTABLE block's offset from the beginning of the file (not including the
  #              block header).
  # * `block_size` - The size of the SEEKTABLE block (not including the block header).
  # * `seek_points` - The number of seek points in the block.
  # * `points` - An array whose indices start at 0 and end at ('seek_points' - 1). Each
  #              `seektable.points[n]` array member contains a struct containing (integer) values:
  #     * `sample_number` - Sample number of first sample in the target frame, or 0xFFFFFFFFFFFFFFFF
  #                         for a placeholder point.
  #     * `offset` - Offset (in bytes) from the first byte of the first frame header to the first
  #                  byte of the target frame's header.
  #     * `frame_samples` - Number of samples in the target frame.
  # Returns nil if SEEKTABLE block is not present.
  def seektable
    @flac.seektable
  end

  # Values extracted from the VORBIS_COMMENT block. Fields are:
  #
  # * `offset` - The VORBIS_COMMENT block's offset from the beginning of the file (not including the
  #              block header).
  # * `block_size` - The size of the VORBIS_COMMENT block (not including the block header).
  # * `vendor_tag` - Typically, this is the name/version of the encoding software.
  # * `comment` - An array of the comment strings, ie: `["ARTIST=Miles Davis", ...]`.
  # Returns nil if VORBIS_COMMENT block is not present.
  def vorbis_comment
    @flac.vorbis_comment
  end

  # Values extracted from the APPLICATION block(s). Fields are:
  #
  # * `offset` - The APPLICATION block's offset from the beginning of the file (not including the
  #              block header).
  # * `block_size` - The size of the APPLICATION block (not including the block header).
  # * `id` - Registered application ID, as a hex string. See http://flac.sourceforge.net/id.html
  # * `name` - Name of the application ID. This will be an empty string for unregistered IDs.
  # * `raw_data` - The raw data associated with the APPLICATION block.
  # * `flac_file` - This is a dictionary with the keys `description` and `mime_type` if the id ==
  #                 `41544348`, which is registered as Flac File, used to embed arbitrary files.
  #                 This is the only ID that FlacInfo parses, and it's header data will not be
  #                 included in `raw_data`, as it is not part of the embedded file. For all other
  #                 registered and unregistered ID values, this hash will be empty.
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
  # `offset`- The PADDING block's offset from the beginning of the file (not including the block
  #           header).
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

  # Values extracted from one or more CUESHEET blocks. Fields are:
  #
  # * `offset` - The CUESHEET block's offset from the beginning of the file (not including the block
  #              header).
  # * `block_size` - The size of the CUESHEET block (not including the block header).
  # * `media_catalog_number` - Media catalogue number, in ASCII printable characters 0x20-0x7e. May
  #                            be nil.
  # * `lead_in` - The number of lead-in samples. This field has meaning only for CD-DA cuesheets.
  #               For other uses it should be 0.
  # * `is_cd` - 1 if the CUESHEET corresponds to a Compact Disc, else 0.
  # * `n_tracks` - The number of tracks.
  # * `cuesheet_tracks` - One or more tracks. Each track is stored as a struct with the fields:
  #     * `offset` - Track offset in samples, relative to the beginning of the FLAC audio stream.
  #     * `track_number` - Track number.
  #     * `isrc` - Track ISRC. This is a 12-digit alphanumeric code. See https://isrc.ifpi.org/.
  #     * `type` - The track type: 0 for audio, 1 for non-audio.
  #     * `preemphasis` - The pre-emphasis flag: 0 for no pre-emphasis, 1 for pre-emphasis.
  #     * `indices` - An array of structs that contain track index points. Each of these structs
  #                   contains the fields:
  #         * `offset` - Offset in samples, relative to the track offset, of the index point.
  #         * `index` - The index point number. Index numbers must be unique within a track.
  # Returns nil if CUESHEET block is not present.
  def cuesheet
    @flac.cuesheet
  end

  def cuesheets
    @flac.cuesheets
  end

  # Values extracted from one or more PICTURE blocks. The attributes are:
  #
  # * `offset` - The PICTURE block's offset from the beginning of the file (not including the block
  #              header).
  # * `block_size` - The size of the PICTURE block (not including the block header).
  # * `type_int` - The picture type according to the ID3v2 APIC frame.
  # * `type_string` - A text value representing the picture type.
  # * `description_string` - A text description of the picture.
  # * `mime_type` - The MIME type string. May be ` -->` to signify that the data part is a URL of
  #                 the picture.
  # * `colour_depth` - The colour depth of the picture in bits-per-pixel.
  # * `n_colours` - For indexed-colour pictures (e.g. GIF), the number of colours used, or 0 for
  #                 non-indexed pictures.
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

  # Query whether the file has structural changes.
  #
  # :call-seq:
  #   dirty?   -> bool
  def dirty?
    @flac.dirty?
  end

  # Return the PATH of the parsed flac file.
  #
  # :call-seq:
  #   path   -> string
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

  # Return an array of all blocks present in the flac.
  #
  # :call-seq:
  #   blocks    -> array
  #
  def blocks
    @flac.blocks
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
  # These methods pretty print metadata blocks individually, or collectively via `meta_flac`. They
  # mimic the output of `metaflac --list`, but do not reproduce it exactly. They are intended for
  # quick inspection only, and the output of these methods should not be considered stable or fixed.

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
  # Raises FlacInfo::Error if SEEKTABLE block is not present.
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
  # Raises FlacInfo::Error if PICTURE block is not present.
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
  # With no arguments, pretty-print all METADATA blocks present to STDOUT. If an optional `target`
  # argument is passed, the output will be written to a file of that name.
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
  # These methods write files to disk. The first two extract and write raw data from PICTURE and
  # APPLICATION blocks, and `write_file` writes any changes to the metadata blocks to disk, either
  # in place, or in a new flac file.

  # Write an embedded image to a file
  #
  # :call-seq:
  #   write_picture()                         -> String
  #   write_picture(outfile: "str")           -> String
  #   write_picture(n: int)                   -> String
  #   write_picture(outfile: "str", n: int)   -> String
  #
  # The arguments are keywords, in any order. The old hash-rocket spelling (<tt>:outfile => "str",
  # :n => 1</tt>) is the same thing. An unknown keyword raises ArgumentError. A Hash held in a
  # variable must be splatted (<tt>write_picture(**opts)</tt>); passing it as a single positional
  # argument raises ArgumentError.
  #
  # `index` is the index of the image to write, counting from 0 in the same order as #pictures. It
  # defaults to 0.
  #
  # The file name is chosen as follows:
  # * `outfile`, if given
  # * otherwise the value of the 'album' tag (any capitalization) followed by `index`, for example
  #   "Kind of Blue0"
  # * otherwise "flac_image" followed by `index`, for example "flac_image0"
  #
  # A dot and the file extension are then appended. The extension always comes from the embedded
  # image's MIME type (image/jpeg gives ".jpeg", image/svg+xml gives ".svg"), never from `outfile`,
  # so <tt>outfile: "cover.png"</tt> for a JPEG writes "cover.png.jpeg". Characters in the album tag
  # that are unsafe in a file name (path separators and control characters) are replaced with "_".
  #
  # Returns the name of the file written. Raises FlacInfo::Error if the file has no pictures, if
  # `index` does not refer to one, or if the picture is a link to an image (MIME type "-->") rather
  # than image data.
  def write_picture(outfile: nil, index: 0)
    @flac.write_picture(index, outfile)
  end

  # Write APPLICATION block raw data to disk
  #
  # :call-seq:
  #   write_application(filename)          -> self or WriteError
  #   write_application(filename, index)   -> self or WriteError
  #
  # The `dest` argument must be provided as the output filename for the embedded data. An optional
  # `index` argument may be passed in case of multiple APPLICATION blocks. Note that in most cases
  # the raw data is written exactly as it is parsed from the block. However, APPLICATION block ID of
  # 'Flac File' (0x41544348) is intended specifically for embedding arbitrary files, so FlacInfo
  # parses its header, and does NOT write this header data to the file. If it did the resulting file
  # would be invalid due to the extra data.
  def write_application(dest, index: 0)
    @flac.write_application(dest, index)
  end

  # Write changes to disk
  #
  # :call-seq:
  #   write_file             -> self or WriteError
  #   write_file(filename)   -> self or WriteError
  #
  # Returns self if the write was successful, otherwise raises FlacInfo:WriteError. If the optional
  # `filename` is passed to the method, then the flac will be written to that file. Otherwise, the
  # original input file name will be used, and the new metadata will be written in place if padding
  # size allows for it.
  def write_file(filename = nil)
    @flac.write_file_to_disk(filename)
  end

  # :section: Mutating methods
  # These methods edit, add, or delete metadata blocks such that the file must be saved or
  # re-written via `write_file` to be persistent. That said, the result of these calls is propagated
  # immediately via the internal state, such that further calls to inspection methods do indicate
  # the changes. Use `dirty?` to determine if the internal state differs from the originally loaded
  # file.

  # Add a PADDING block
  #
  # :call-seq:
  #   add_padding()                    -> Padding
  #   add_padding(size: int)           -> Padding
  #
  # With no arguments, a PADDING block of size 4096 bytes is appended to the end of the metadata
  # blocks. The method also takes an optional `size` argument to specify the size of the PADDING
  # block to construct. Note that the `size` argument must be between 0 and 16777215 or a
  # FlacInfo::Error exception will be raised. Returns the new Padding object.
  def add_padding(size = 4096)
    @flac.add_padding(size)
  end

  # Delete a PADDING block
  #
  # :call-seq:
  #   delete_padding()                    -> Padding
  #   delete_padding(index: int)          -> Padding
  #
  # With no arguments, the first PADDING block is deleted from the block array. An optional `index`
  # argument may be passed to indicate which PADDING block to delete in case of multiples. Returns
  # the deleted Padding object.
  def delete_padding(index: 0)
    @flac.delete_padding(index)
  end

  # Resize a PADDING block
  #
  # :call-seq:
  #   resize_padding()                         -> Padding
  #   resize_padding(index: int, size: int)    -> Padding
  #
  # With no arguments, the first PADDING block is resized to 4096 bytes. An optional `index`
  # argument may be passed to indicate which PADDING block to resize in case of multiples. An
  # optional `size` argument may be passed to specify the size of the resized PADDING block. Note
  # that the `size` argument must be between 0 and 16777215 or a FlacInfo::Error exception will be
  # raised. Returns the new Padding object.
  def resize_padding(size = 4096, index: 0)
    @flac.resize_padding(index, size)
  end

  # Merge multiple PADDING blocks
  #
  # :call-seq:
  #   merge_padding()           -> Padding
  #
  # Merges all existing padding blocks into a single block with a size equal the sum of sizes of the
  # merged Padding blocks. Returns the merged Padding object, or raises FlacInfo::Error if there are
  # less than 2 Padding blocks in the file.
  def merge_padding
    @flac.merge_padding
  end

  # Add a PICTURE block (embed an image)
  #
  # :call-seq:
  #   add_picture(path)
  #   add_picture(path, attributes = {})
  #
  # Adds a PICTURE block to the flac file. The only manditory argument is the path to the picture
  # file, however, for best results, more arguments *should* be passed in the `attributes` hash.
  # These arguments need to have specific keys, which are:
  # * `:type_int` - An integer from 0 to 20 inclusive, denoting the semantic picture type.
  # * `:description_string` - UTF-8 text that describes the image.
  # * `:mime_type` - ASCII text that denotes the image's mime type.
  # * `:colour_depth` - a 32 bit integer that denotes the The color depth of the picture.
  # * `:n_colours` - a 32 bit integer that denotes indexed-color pictures (e.g. GIF).
  # * `:width` - a 32 bit integer, image hieght in pixels.
  # * `:height` - a 32 bit integer, image width in pixels.
  #
  # All numeric args must fit in an unsigned 32-bit integer type, which means a minimum value of 0,
  # and a maximum value of 4,294,967,295. The default if a numeric arg is not passed is 0. The two
  # string arguments are not bounded by size, and if not passed they default to '', the empty
  # string. At a high level, it is important to note that these values are not used by the flac file
  # directly, rather, they are possibly used by third-party hardware and software that supports flac
  # format, when displaying the images in thier interfaces. It is on the user to ensure valid values
  # are passed for their specific use case.
  #
  # FlacInfo directly supports three image types: jpg, png, and gif. If `path` leads to one of these
  # image types, then `:mime_type`, `:colour_depth`, `:n_colours`, `:width`, and `:height` will be
  # populated automatically by code that sniffs the image's headers. For all other image types,
  # these values should be passed manually.
  #
  # Raises FlacInfo::Error if path is invalid/inaccessible, or if one of the passed hash keys does
  # not conform to one of the listed types above.
  def add_picture(path, attributes = {})
    @flac.add_picture(path, attributes)
  end

  # Delete a PICTURE block
  #
  # :call-seq:
  #   delete_picture()                    -> Picture
  #   delete_picture(index: int)          -> Picture
  #
  # With no arguments, the first PICTURE block is deleted from the block array. An optional `index`
  # argument may be passed to indicate which PICTURE block to delete in case of multiples. Raises
  # FlacInfo::Error if a PICTURE block is not present, or if the `index` argument is out of bounds.
  def delete_picture(index: 0)
    @flac.delete_picture(index)
  end

  # Add an APPLICATION block to the file.
  #
  # :call-seq:
  #   add_application_block(app_id, payload)   -> bool
  #
  # `app_id` is the 32-bit registered application ID, as per https://xiph.org/flac/id.html. That
  # said, FlacInfo will allow any arbitrary 32-bit value for this field, registered or not.
  # `payload` is a binary string of the raw data to embed in the block. Note that registered
  # application IDs may specify their own headers and data in a specific format, and these
  # specifications are not known to FlacInfo. Anything passed via `payload` will be added to the
  # block as-is, so only use this method if you know what you are doing. If you just want to embed
  # an arbitrary file to the flac file, use `add_flacfile`, which will build the proper header for
  # you. Furthermore, if you want to add a picture to be displayed by software/hardware that
  # supports embedded image display, you almost certainly want to use `add_picture`.
  def add_application(app_id = 0, payload = ''.b)
    @flac.create_application_block(app_id, payload)
  end

  # Add a FlacFile APPLICATION block to the file.
  #
  # :call-seq:
  #   FlacInfo.add_flacfile(file, description, mime_type)   -> bool
  #
  # 'FlacFile' is a specific, registered APPLICATION block that allows for embedding of arbitrary
  # files within the Flac. It has an ID of 0x41544348 with ASCII rendition 'ATCH'. FlacFile has a
  # very simple header:
  # * [1 byte]   Description length
  # * [variable] Description (UTF-8, max 255 bytes)
  # * [1 byte]   MIME type length
  # * [variable] MIME type (UTF-8, max 255 bytes)
  # * [variable] File contents
  #
  # This method requires 3 arguments: `file` is the path of the file to embed. `description` is a
  # plain-text description of the file contents, and `mime_type` is the mime type of the embedded
  # file. The header will be generated automatically, and prepended to the file payload.
  #
  # The `mime_type` argument is not verified for correctness, but is typically used by some
  # applications as a 'hint' as to the file contents. If you're not sure what to use here, some
  # common mime types are:
  #
  # * `text/html` - HTML page.
  # * `text/plain` - Plain text.
  # * `text/plain;charset=UTF-8` - UTF8 encoded text.
  # * `text/markdown` - Markdown formatted plain text
  # * `application/json` - JSON data.
  # * `image/jpeg` - JPEG image.
  # * `application/pdf` - PDF document.
  # * `application/zip` - ZIP archive.
  # * `application/octet-stream` - unknown or generic binary data.
  def add_flacfile(file, description, mime_type)
    raise Error, 'Description byte size must be < 256' if description.bytesize > 255

    raise Error, 'Mime type byte size must be < 256' if mime_type.bytesize > 255

    payload = ''.b
    payload << [description.bytesize].pack('C')
    payload << description.b
    payload << [mime_type.bytesize].pack('C')
    payload << mime_type.b
    payload << File.binread(file)

    # Route it through the generic application block constructor.
    @flac.create_application_block(0x41544348, payload)
  end

  # Delete an APPLICATION block
  #
  # :call-seq:
  #   delete_application()                    -> Application
  #   delete_application(index: int)          -> Application
  #
  # With no arguments, the first APPLICATION block is deleted from the block array. An optional
  # `index` argument may be passed to indicate which APPLICATION block to delete in case of
  # multiples. Raises FlacInfo::Error if an APPLICATION block is not present, or if the `index`
  # argument is out of bounds.
  def delete_application(index: 0)
    @flac.delete_application(index)
  end

  # Delete a SEEKTABLE block
  #
  # :call-seq:
  #   delete_seektable()                    -> Seektable
  #
  # Deletes the SEEKTABLE block from the block array. Raises FlacInfo::Error if a SEEKTABLE block is
  # not present.
  def delete_seektable
    @flac.delete_seektable
  end

  # Delete a CUESHEET block
  #
  # :call-seq:
  #   delete_cuesheet()                    -> Cuesheet
  #   delete_cuesheet(index: int)          -> Cuesheet
  #
  # With no arguments, the first CUESHEET block is deleted from the block array. An optional
  # `index` argument may be passed to indicate which CUESHEET block to delete in case of
  # multiples. Raises FlacInfo::Error if a CUESHEET block is not present, or if the `index`
  # argument is out of bounds.
  def delete_cuesheet(index: 0)
    @flac.delete_cuesheet(index)
  end

  # :section: Deprecated methods
  # The following methods are deprecated and will be removed in any 3.0.0 release of FlacInfo-rb.
  # Using these methods will result in a deprecation warning being printed, which will point to the
  # preferred method to use instead. To discourage their use, these methods do not have RDoc
  # documentation as the rest of the API methods do.
  def hastag?(name) # :nodoc:
    Deprecation.warn('FlacInfo#hastag?', 'FlacInfo#tags.key?')
    tags.key?(name)
  end

  def comment_add(str) # :nodoc:
    Deprecation.warn('FlacInfo#comment_add', 'FlacInfo#tags.add')
    # splits on the FIRST '='
    name, sep, value = str.to_s.partition('=')
    raise FlacInfoError, 'comment must be NAME=VALUE' if sep.empty?

    # "K=" gives value ""
    tags.add(name, value)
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
    @flac.write_file_to_disk(path)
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

    # Validate block STREAMINFO is present
    raise ReadError, 'No STREAMINFO block found! Invalid flac file!' if @flac.streaminfo.nil?
    # Validate that STREAMINFO block is 34 bytes
    if @flac.streaminfo.block_size != 34
      raise ReadError, "Invalid STREAMINFO block size: #{@flac.streaminfo.block_size}"
    end
    # Validate STREAMINFO block is in first position
    if @flac.streaminfo.offset != 8
      raise ReadError, 'Invalid STREAMINFO block is not in first position'
    end

    # Validate number of blocks by type
    #
    # The Flac spec explicitly states that there may be only one of STREAMINFO, SEEKTABLE or
    # VORBIS_COMMENT. It further states that there may be multiple PADDING, PICTURE, or APPLICATION
    # blocks. The spec seems to not have an opinion on the number of CUESHEET blocks, so we
    # permissively allow multiples.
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
