# frozen_string_literal: true

class FlacInfo
  # Reads the fields a PICTURE block needs from PNG, JPEG and GIF data, with no dependencies.
  # Follows the conventions of libFLAC's own picture importer. Returns nil for anything else.
  module ImageProbe
    Info = Struct.new(:mime_type, :width, :height, :depth, :colours, keyword_init: true)

    PNG_SIGNATURE = "\x89PNG\r\n\x1a\n".b
    # samples per pixel; type 3 (indexed) is handled below
    PNG_SAMPLES   = { 0 => 1, 2 => 3, 4 => 2, 6 => 4 }.freeze

    def self.call(data)
      data = data.b
      png(data) || jpeg(data) || gif(data)
    end

    def self.png(d)
      unless d.bytesize >= 29 && d.byteslice(0, 8) == PNG_SIGNATURE && d.byteslice(12, 4) == 'IHDR'
        return
      end

      width, height, bit_depth, color_type = d.byteslice(16, 10).unpack('NNCC')
      if color_type == 3
        Info.new(mime_type: 'image/png', width: width, height: height, depth: 24,
                 colours: png_palette_size(d))
      elsif (samples = PNG_SAMPLES[color_type])
        Info.new(mime_type: 'image/png', width: width, height: height, depth: bit_depth * samples,
                 colours: 0)
      end
    end

    def self.png_palette_size(d)
      pos = 8
      while pos + 8 <= d.bytesize
        length, type = d.byteslice(pos, 8).unpack('Na4')
        return length / 3 if type == 'PLTE'
        return 0 if %w[IDAT IEND].include?(type)

        pos += 12 + length
      end
      0
    end

    def self.jpeg(d)
      return unless d.byteslice(0, 2) == "\xFF\xD8".b

      pos = 2
      while pos + 4 <= d.bytesize
        return unless d.getbyte(pos) == 0xFF

        pos += 1 while d.getbyte(pos + 1) == 0xFF # fill bytes
        marker = d.getbyte(pos + 1)
        # scan or end reached with no frame header
        return if marker.nil? || marker == 0xDA || marker == 0xD9

        length = d.byteslice(pos + 2, 2).unpack1('n')
        # SOFn; not DHT, JPG, DAC
        if (0xC0..0xCF).cover?(marker) && ![0xC4, 0xC8, 0xCC].include?(marker)
          return unless pos + 10 <= d.bytesize

          precision, height, width, components = d.byteslice(pos + 4, 6).unpack('CnnC')
          return Info.new(mime_type: 'image/jpeg', width: width, height: height,
                          depth: precision * components, colours: 0)
        end
        pos += 2 + length
      end
      nil
    end

    def self.gif(d)
      return unless d.bytesize >= 14 && d.byteslice(0, 3) == 'GIF'

      width, height, flags = d.byteslice(6, 5).unpack('vvC')
      Info.new(mime_type: 'image/gif', width: width, height: height, depth: 24,
               colours: 1 << ((flags & 7) + 1))
    end
  end
end
