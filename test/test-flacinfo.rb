#!/usr/bin/ruby

$LOAD_PATH.unshift File.join(File.dirname(__FILE__), '..', 'lib')

require 'test/unit'
require 'stringio'
require 'flacinfo'

# Here we just test that the values from our known, trusty reference flac parse correctly.
class TestReferenceFlacParsing < Test::Unit::TestCase

  def setup
    @flac = FlacInfo.new('test.flac')
  end

  # Exposes a bug in header parsing
  def test_24_bit_block_lengths
    [0, 255, 256, 65_535, 65_536, 65_537, 329_161, 0xFFFFFF].each do |size|
      bytes = [(0 << 31) | (1 << 24) | size].pack('N')
      header = FlacInfo::BlockHeader.read(StringIO.new(bytes))
      assert_equal size, header.block_size, "size #{size}"
      assert_equal 1, header.type
    end
    assert_raises(FlacInfo::ReadError) { FlacInfo::BlockHeader.read(StringIO.new("\x00\x00")) }
  end

  def test_streaminfo
    assert_equal(34,      @flac.streaminfo.block_size)
    assert_equal(8,       @flac.streaminfo.offset)
    assert_equal(4096,    @flac.streaminfo.minimum_block)
    assert_equal(4096,    @flac.streaminfo.maximum_block)
    assert_equal(4454,    @flac.streaminfo.minimum_frame)
    assert_equal(7491,    @flac.streaminfo.maximum_frame)
    assert_equal(44_100,  @flac.streaminfo.samplerate)
    assert_equal(2,       @flac.streaminfo.channels)
    assert_equal(16,      @flac.streaminfo.bits_per_sample)
    assert_equal(663_552, @flac.streaminfo.total_samples)
    assert_equal('8cde6ba4d9b7458f1446215941ea5e1b', @flac.streaminfo.md5)
  end

  def test_vorbis_comments
    assert_equal(598, @flac.vorbis_comment.block_size)
    assert_equal(598, @flac.vorbis_comment['block_size'])
    assert_equal(46,  @flac.vorbis_comment.offset)
    assert_equal(46,  @flac.vorbis_comment['offset'])
    assert_equal('reference libFLAC 1.2.0 20070715', @flac.vorbis_comment.vendor_tag)
    assert_equal('reference libFLAC 1.2.0 20070715', @flac.vorbis_comment['vendor_tag'])
  end

  def test_tags
    assert_equal('The First Title, A Second Title: To Test Duplicate Tags', @flac.tags['TITLE'])
    assert_equal('Darren Kirby', @flac.tags['ARTIST'])
    assert_equal('Café naïve déjà vu — Ελληνικά', @flac.tags['UTF8_1'])
    assert_equal('こんにちは世界！你好世界！こんにちは ☃ ★ €', @flac.tags['UTF8_2'])
    assert_equal('Hello 🌍 🎵 🎸 🦉 — 𝄞', @flac.tags['UTF8_3'])
    assert_equal('Français, 日本語, Ελληνικά, Кириллица, العربية, हिन्दी, 한국어, 🌲🦅🎶', @flac.tags['UTF8_4'])
    assert_equal('A simple reference flac for the unit tests', @flac.tags['DESCRIPTION'])
    assert_equal('Spoken Word', @flac.tags['GENRE'])
    assert_equal('Wed Aug 15 14:28:07 2007', @flac.tags['DATE'])
    assert_equal('IN UR COMPUTER READING UR FLACS', @flac.tags['LOCATION'])
    # Test case-insensitivity
    assert_equal('The First Title, A Second Title: To Test Duplicate Tags', @flac.tags['title'])
    assert_equal('Darren Kirby', @flac.tags['artist'])
    assert_equal('Café naïve déjà vu — Ελληνικά', @flac.tags['utf8_1'])
    assert_equal('こんにちは世界！你好世界！こんにちは ☃ ★ €', @flac.tags['utf8_2'])
    assert_equal('A simple reference flac for the unit tests', @flac.tags['description'])
    assert_equal('Spoken Word', @flac.tags['genre'])
    assert_equal('Wed Aug 15 14:28:07 2007', @flac.tags['date'])
    assert_equal('IN UR COMPUTER READING UR FLACS', @flac.tags['location'])
    # Test duplicate tags
    assert_equal ['The First Title', 'A Second Title: To Test Duplicate Tags'], @flac.tags.all('TITLE')
    # # one key, not two
    assert_equal(1, @flac.tags.keys.count { |k| k.casecmp?('title') })
  end

  def test_picture_one
    assert_equal(2, @flac.pictures.length)
    assert_equal(15_921, @flac.pictures[0].block_size)
    assert_equal(648, @flac.pictures[0].offset)
    assert_equal('image/png', @flac.pictures[0].mime_type)
    assert_equal('Artist/performer', @flac.pictures[0].type_string)
    assert_equal(8, @flac.pictures[0].type_int)
    assert_equal('The author of flacinfo', @flac.pictures[0].description_string)
    assert_equal(0, @flac.pictures[0].n_colours)
    assert_equal(32, @flac.pictures[0].colour_depth)
    assert_equal(99, @flac.pictures[0].height)
    assert_equal(100, @flac.pictures[0].width)
    assert_equal(711, @flac.pictures[0].raw_data_offset)
    assert_equal(15_858, @flac.pictures[0].raw_data_length)
  end

  def test_picture_two
    assert_equal(2, @flac.pictures.length)
    assert_equal(22_183, @flac.pictures[1].block_size)
    assert_equal(16_573, @flac.pictures[1].offset)
    assert_equal('image/jpeg', @flac.pictures[1].mime_type)
    assert_equal('Other', @flac.pictures[1].type_string)
    assert_equal(0, @flac.pictures[1].type_int)
    assert_equal('A silly picture for the unit test', @flac.pictures[1].description_string)
    assert_equal(0, @flac.pictures[1].n_colours)
    assert_equal(24, @flac.pictures[1].colour_depth)
    assert_equal(353, @flac.pictures[1].height)
    assert_equal(507, @flac.pictures[1].width)
    assert_equal(16_648, @flac.pictures[1].raw_data_offset)
    assert_equal(22_108, @flac.pictures[1].raw_data_length)
  end

  def test_padding
    assert_equal(258,    @flac.padding.block_size)
    assert_equal(38_760, @flac.padding.offset)
  end

end

# Test that an unchanged write to a copy file is byte-to-byte identical to the reference file.
class TestReferenceFlacCopy < Test::Unit::TestCase

  def setup
    @ref = FlacInfo.new('test.flac')
    @ref.write_file('copy.flac')
    @flac = FlacInfo.new('copy.flac')
  end

  def test_streaminfo
    assert_equal(34,      @flac.streaminfo.block_size)
    assert_equal(8,       @flac.streaminfo.offset)
    assert_equal(4096,    @flac.streaminfo.minimum_block)
    assert_equal(4096,    @flac.streaminfo.maximum_block)
    assert_equal(4454,    @flac.streaminfo.minimum_frame)
    assert_equal(7491,    @flac.streaminfo.maximum_frame)
    assert_equal(44_100,  @flac.streaminfo.samplerate)
    assert_equal(2,       @flac.streaminfo.channels)
    assert_equal(16,      @flac.streaminfo.bits_per_sample)
    assert_equal(663_552, @flac.streaminfo.total_samples)
    assert_equal('8cde6ba4d9b7458f1446215941ea5e1b', @flac.streaminfo.md5)
  end

  def test_vorbis_comments
    assert_equal(598, @flac.vorbis_comment.block_size)
    assert_equal(598, @flac.vorbis_comment['block_size'])
    assert_equal(46,  @flac.vorbis_comment.offset)
    assert_equal(46,  @flac.vorbis_comment['offset'])
    assert_equal('reference libFLAC 1.2.0 20070715', @flac.vorbis_comment.vendor_tag)
    assert_equal('reference libFLAC 1.2.0 20070715', @flac.vorbis_comment['vendor_tag'])
  end

  def test_tags
    assert_equal('The First Title, A Second Title: To Test Duplicate Tags', @flac.tags['TITLE'])
    assert_equal('Darren Kirby', @flac.tags['ARTIST'])
    assert_equal('Café naïve déjà vu — Ελληνικά', @flac.tags['UTF8_1'])
    assert_equal('こんにちは世界！你好世界！こんにちは ☃ ★ €', @flac.tags['UTF8_2'])
    assert_equal('Hello 🌍 🎵 🎸 🦉 — 𝄞', @flac.tags['UTF8_3'])
    assert_equal('Français, 日本語, Ελληνικά, Кириллица, العربية, हिन्दी, 한국어, 🌲🦅🎶', @flac.tags['UTF8_4'])
    assert_equal('A simple reference flac for the unit tests', @flac.tags['DESCRIPTION'])
    assert_equal('Spoken Word', @flac.tags['GENRE'])
    assert_equal('Wed Aug 15 14:28:07 2007', @flac.tags['DATE'])
    assert_equal('IN UR COMPUTER READING UR FLACS', @flac.tags['LOCATION'])
    # Test case-insensitivity
    assert_equal('The First Title, A Second Title: To Test Duplicate Tags', @flac.tags['title'])
    assert_equal('Darren Kirby', @flac.tags['artist'])
    assert_equal('Café naïve déjà vu — Ελληνικά', @flac.tags['utf8_1'])
    assert_equal('こんにちは世界！你好世界！こんにちは ☃ ★ €', @flac.tags['utf8_2'])
    assert_equal('A simple reference flac for the unit tests', @flac.tags['description'])
    assert_equal('Spoken Word', @flac.tags['genre'])
    assert_equal('Wed Aug 15 14:28:07 2007', @flac.tags['date'])
    assert_equal('IN UR COMPUTER READING UR FLACS', @flac.tags['location'])
    # Test duplicate tags
    assert_equal ['The First Title', 'A Second Title: To Test Duplicate Tags'], @flac.tags.all('TITLE')
    # # one key, not two
    assert_equal(1, @flac.tags.keys.count { |k| k.casecmp?('title') })
  end

  def test_picture_one
    assert_equal(2, @flac.pictures.length)
    assert_equal(15_921, @flac.pictures[0].block_size)
    assert_equal(648, @flac.pictures[0].offset)
    assert_equal('image/png', @flac.pictures[0].mime_type)
    assert_equal('Artist/performer', @flac.pictures[0].type_string)
    assert_equal(8, @flac.pictures[0].type_int)
    assert_equal('The author of flacinfo', @flac.pictures[0].description_string)
    assert_equal(0, @flac.pictures[0].n_colours)
    assert_equal(32, @flac.pictures[0].colour_depth)
    assert_equal(99, @flac.pictures[0].height)
    assert_equal(100, @flac.pictures[0].width)
    assert_equal(711, @flac.pictures[0].raw_data_offset)
    assert_equal(15_858, @flac.pictures[0].raw_data_length)
  end

  def test_picture_two
    assert_equal(2, @flac.pictures.length)
    assert_equal(22_183, @flac.pictures[1].block_size)
    assert_equal(16_573, @flac.pictures[1].offset)
    assert_equal('image/jpeg', @flac.pictures[1].mime_type)
    assert_equal('Other', @flac.pictures[1].type_string)
    assert_equal(0, @flac.pictures[1].type_int)
    assert_equal('A silly picture for the unit test', @flac.pictures[1].description_string)
    assert_equal(0, @flac.pictures[1].n_colours)
    assert_equal(24, @flac.pictures[1].colour_depth)
    assert_equal(353, @flac.pictures[1].height)
    assert_equal(507, @flac.pictures[1].width)
    assert_equal(16_648, @flac.pictures[1].raw_data_offset)
    assert_equal(22_108, @flac.pictures[1].raw_data_length)
  end

  def test_padding
    assert_equal(258,    @flac.padding.block_size)
    assert_equal(38_760, @flac.padding.offset)
  end

  def test_identical_bytes
    assert_equal File.binread('test.flac'), File.binread('copy.flac')
  end

  def teardown
    FileUtils.rm_f('copy.flac')
  end
end

# Test that adding tags produces correct results in the realtime/in-memory view, and that the changes persist in a saved
# copy.
class TestAddTagsPersistent < Test::Unit::TestCase

  def setup
    @flac = FlacInfo.new('test.flac')
  end

  def test_add_tags
    @flac.tags['FOO'] = 'The root of suffering is attachment. Buddha'
    @flac.tags['BAR'] = 'Wisely, and slow. They stumble that run fast. William Shakespeare'
    @flac.tags['BAZ'] = 'The greatest wealth is to live content with little. Plato'

    assert_equal('The root of suffering is attachment. Buddha', @flac.tags['FOO'])
    assert_equal('The root of suffering is attachment. Buddha', @flac.tags['foo'])
    assert_equal('Wisely, and slow. They stumble that run fast. William Shakespeare', @flac.tags['BAR'])
    assert_equal('Wisely, and slow. They stumble that run fast. William Shakespeare', @flac.tags['bar'])
    assert_equal('The greatest wealth is to live content with little. Plato', @flac.tags['BAZ'])
    assert_equal('The greatest wealth is to live content with little. Plato', @flac.tags['baz'])

    # Add UTF8 tags
    @flac.tags.add('one', 'Кириллица')
    @flac.tags.add('two', 'Ελληνικά')
    @flac.tags.add('three', 'Café naïve déjà vu')
    @flac.tags.add('COMMENT', 'UTF-8 é°Æü')

    assert_equal('Кириллица', @flac.tags['ONE'])
    assert_equal('Ελληνικά', @flac.tags['TWO'])
    assert_equal('Café naïve déjà vu', @flac.tags['THREE'])
    assert_equal('UTF-8 é°Æü', @flac.tags['COMMENT'])

    # Test that the new offsets/block sizes are correctly reported in memory
    assert_equal(34,     @flac.streaminfo.block_size)
    assert_equal(8,      @flac.streaminfo.offset)
    assert_equal(895,    @flac.vorbis_comment.block_size)
    assert_equal(46,     @flac.vorbis_comment.offset)
    assert_equal(15_921, @flac.pictures[0].block_size)
    assert_equal(945,    @flac.pictures[0].offset)
    assert_equal(22_183, @flac.pictures[1].block_size)
    assert_equal(16_870, @flac.pictures[1].offset)
    assert_equal(258,    @flac.padding.block_size)
    assert_equal(39_057, @flac.padding.offset)

    @flac.write_file('copy.flac')
    @copy = FlacInfo.new('copy.flac')

    # Test the offsets and block sizes in the copy
    assert_equal(34,     @copy.streaminfo.block_size)
    assert_equal(8,      @copy.streaminfo.offset)
    assert_equal(895,    @copy.vorbis_comment.block_size)
    assert_equal(46,     @copy.vorbis_comment.offset)
    assert_equal(15_921, @copy.pictures[0].block_size)
    assert_equal(945,    @copy.pictures[0].offset)
    assert_equal(22_183, @copy.pictures[1].block_size)
    assert_equal(16_870, @copy.pictures[1].offset)
    assert_equal(258,    @copy.padding.block_size)
    assert_equal(39_057, @copy.padding.offset)

    # Test old tags in the copy
    assert_equal('The First Title, A Second Title: To Test Duplicate Tags', @copy.tags['TITLE'])
    assert_equal('Darren Kirby', @copy.tags['ARTIST'])
    assert_equal('Café naïve déjà vu — Ελληνικά', @copy.tags['UTF8_1'])
    assert_equal('こんにちは世界！你好世界！こんにちは ☃ ★ €', @copy.tags['UTF8_2'])
    assert_equal('Hello 🌍 🎵 🎸 🦉 — 𝄞', @copy.tags['UTF8_3'])
    assert_equal('Français, 日本語, Ελληνικά, Кириллица, العربية, हिन्दी, 한국어, 🌲🦅🎶', @copy.tags['UTF8_4'])
    assert_equal('A simple reference flac for the unit tests', @copy.tags['DESCRIPTION'])
    assert_equal('Spoken Word', @copy.tags['GENRE'])
    assert_equal('Wed Aug 15 14:28:07 2007', @copy.tags['DATE'])
    assert_equal('IN UR COMPUTER READING UR FLACS', @copy.tags['LOCATION'])
    # Test case-insensitivity
    assert_equal('The First Title, A Second Title: To Test Duplicate Tags', @copy.tags['title'])
    assert_equal('Darren Kirby', @copy.tags['artist'])
    assert_equal('Café naïve déjà vu — Ελληνικά', @copy.tags['utf8_1'])
    assert_equal('こんにちは世界！你好世界！こんにちは ☃ ★ €', @copy.tags['utf8_2'])
    assert_equal('A simple reference flac for the unit tests', @copy.tags['description'])
    assert_equal('Spoken Word', @copy.tags['genre'])
    assert_equal('Wed Aug 15 14:28:07 2007', @copy.tags['date'])
    assert_equal('IN UR COMPUTER READING UR FLACS', @copy.tags['location'])
    # Test duplicate tags
    assert_equal ['The First Title', 'A Second Title: To Test Duplicate Tags'], @copy.tags.all('TITLE')
    # # one key, not two
    assert_equal(1, @copy.tags.keys.count { |k| k.casecmp?('title') })

    # Test new tags in the copy
    assert_equal('The root of suffering is attachment. Buddha', @copy.tags['FOO'])
    assert_equal('The root of suffering is attachment. Buddha', @copy.tags['foo'])
    assert_equal('Wisely, and slow. They stumble that run fast. William Shakespeare', @copy.tags['BAR'])
    assert_equal('Wisely, and slow. They stumble that run fast. William Shakespeare', @copy.tags['bar'])
    assert_equal('The greatest wealth is to live content with little. Plato', @copy.tags['BAZ'])
    assert_equal('The greatest wealth is to live content with little. Plato', @copy.tags['baz'])
    assert_equal('Кириллица', @copy.tags['ONE'])
    assert_equal('Ελληνικά', @copy.tags['TWO'])
    assert_equal('Café naïve déjà vu', @copy.tags['THREE'])
  end

  def teardown
    FileUtils.rm_f('copy.flac')
  end
end

class TestFlacInfoFileTwo < Test::Unit::TestCase

  def setup
    @flac = FlacInfo.new('test2.flac')
  end

  def test_streaminfo
    assert_equal(34,        @flac.streaminfo.block_size)
    assert_equal(8,         @flac.streaminfo.offset)
    assert_equal(4096,      @flac.streaminfo.minimum_block)
    assert_equal(4096,      @flac.streaminfo.maximum_block)
    assert_equal(3627,      @flac.streaminfo.minimum_frame)
    assert_equal(17_933,    @flac.streaminfo.maximum_frame)
    assert_equal(44_100,    @flac.streaminfo.samplerate)
    assert_equal(2,         @flac.streaminfo.channels)
    assert_equal(24,        @flac.streaminfo.bits_per_sample)
    assert_equal(5_440_923, @flac.streaminfo.total_samples)
    assert_equal('4dd6616fecef46efa5aaa5a271fc131f', @flac.streaminfo.md5)
  end

  def test_seektable
    assert_equal(648,          @flac.seektable.block_size)
    assert_equal(46,           @flac.seektable.offset)
    assert_equal(36,           @flac.seektable.seek_points)
    assert_equal(151_552,      @flac.seektable.points[1][0])
    assert_equal(473_295,      @flac.seektable.points[1][1])
    assert_equal(4096,         @flac.seektable.points[1][2])

    expected = [
      [0, 0, 4096],
      [151_552, 473_295, 4096],
      [307_200, 937_238, 4096],
      [462_848, 1_481_586, 4096],
      [614_400, 2_057_468, 4096],
      [770_048, 2_629_070, 4096],
      [925_696, 3_193_589, 4096],
      [1_077_248, 3_748_233,  4096],
      [1_232_896, 4_326_683,  4096],
      [1_388_544, 4_838_892,  4096],
      [1_540_096, 5_361_811,  4096],
      [1_695_744, 5_955_921,  4096],
      [1_851_392, 6_507_012,  4096],
      [2_002_944, 7_005_433,  4096],
      [2_158_592, 7_607_035,  4096],
      [2_314_240, 8_186_470,  4096],
      [2_465_792, 8_744_611,  4096],
      [2_621_440, 9_326_616,  4096],
      [2_777_088, 9_885_412,  4096],
      [2_928_640, 10_447_695, 4096],
      [3_084_288, 10_985_464, 4096],
      [3_239_936, 11_543_877, 4096],
      [3_395_584, 12_066_854, 4096],
      [3_547_136, 12_616_186, 4096],
      [3_702_784, 13_151_076, 4096],
      [3_858_432, 13_747_535, 4096],
      [4_009_984, 14_317_119, 4096],
      [4_165_632, 14_878_074, 4096],
      [4_321_280, 15_463_165, 4096],
      [4_472_832, 16_036_096, 4096],
      [4_628_480, 16_581_406, 4096],
      [4_784_128, 17_161_957, 4096],
      [4_935_680, 17_709_685, 4096],
      [5_091_328, 18_238_518, 4096],
      [5_246_976, 18_791_132, 4096],
      [5_398_528, 19_205_050, 4096]
    ]

    @flac.seektable.points.each_with_index do |p, i|
      assert_equal(expected[i][0], p.sample_number)
      assert_equal(expected[i][1], p.offset)
      assert_equal(expected[i][2], p.frame_samples)
    end

    actual = @flac.seektable.points.map { |p| [p.sample_number, p.offset, p.frame_samples] }
    assert_equal expected, actual
  end

  def test_vorbis_comments
    assert_equal(353, @flac.vorbis_comment.block_size)
    assert_equal(698, @flac.vorbis_comment.offset)
    assert_equal(353, @flac.vorbis_comment['block_size'])
    assert_equal(698, @flac.vorbis_comment['offset'])
    assert_equal('reference libFLAC 1.4.2 20221022', @flac.vorbis_comment.vendor_tag)
    assert_equal('reference libFLAC 1.4.2 20221022', @flac.vorbis_comment['vendor_tag'])
  end

  def test_tags
    assert_equal('Oh My Stars', @flac.tags['TITLE'])
    assert_equal('Treacle Cutters', @flac.tags['ARTIST'])
    assert_equal('01', @flac.tags['TRACKNUMBER'])
    assert_equal('Recorded by Lori Weidenhammer (vocals) and Darren Kirby (guitar) using Audacity.',
                 @flac.tags['COMMENT'])
    assert_equal('Recorded by Lori Weidenhammer (vocals) and Darren Kirby (guitar) using Audacity.',
                 @flac.tags['DESCRIPTION'])
    assert_equal('Singer Songwriter', @flac.tags['GENRE'])
    assert_equal('2025', @flac.tags['DATE'])
    assert_equal('Unreleased', @flac.tags['ALBUM'])
    # Test case-insensitivity
    assert_equal('Oh My Stars', @flac.tags['title'])
    assert_equal('Treacle Cutters', @flac.tags['artist'])
    assert_equal('01', @flac.tags['tracknumber'])
    assert_equal('Recorded by Lori Weidenhammer (vocals) and Darren Kirby (guitar) using Audacity.',
                 @flac.tags['comment'])
    assert_equal('Recorded by Lori Weidenhammer (vocals) and Darren Kirby (guitar) using Audacity.',
                 @flac.tags['description'])
    assert_equal('Singer Songwriter', @flac.tags['genre'])
    assert_equal('2025', @flac.tags['date'])
    assert_equal('Unreleased', @flac.tags['album'])
  end
end

class TestFlacInfoFileThree < Test::Unit::TestCase
  def setup
    @flac = FlacInfo.new('test3.flac')
  end

  def test_vorbis_comment_utf8
    assert_equal('UTF-8 é°Æü', @flac.tags['COMMENT'])
  end
end
