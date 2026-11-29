# frozen_string_literal: true

require_relative 'blocks/application'
require_relative 'blocks/cuesheet'
require_relative 'blocks/padding'
require_relative 'blocks/picture'
require_relative 'blocks/seektable'
require_relative 'blocks/streaminfo'
require_relative 'blocks/unknown'
require_relative 'blocks/vorbis_comment'

class FlacInfo
  # Mapping from block types to the classes that represent them. Defined down here, as otherwise we get an undefined
  # constant error because these classes must be instantiated. This table is used for the dynamic dispatch in the
  # read_header method in the Stream class.
  BLOCK_TYPES = {
    0 => Streaminfo,
    1 => Padding,
    2 => Application,
    3 => Seektable,
    4 => VorbisComment,
    5 => Cuesheet,
    6 => Picture
  }.freeze
end
