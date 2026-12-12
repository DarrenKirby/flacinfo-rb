# frozen_string_literal: true

class FlacInfo
  # A live, Hash-like view of the Vorbis comments in a FLAC file.
  # Holds no data of its own; everything is derived from the block's raw strings.
  class Tags
    include Enumerable

    # Lets a VorbisComment block act as its own source (the block exists by definition).
    BlockSource = Struct.new(:vorbis_comment) do
      def ensure_vorbis_comment
        vorbis_comment
      end
    end

    LEGACY_KEYS = %w[vendor_tag block_size offset].freeze
    NAME_RE     = /\A[\x20-\x3C\x3E-\x7D]+\z/ # printable ASCII except '=' and '~'

    def initialize(source)
      @source = source
    end

    # ---- reads -------------------------------------------------------

    def [](name)
      values = all(name)
      return values.join(', ') unless values.empty?

      # Phase 5 only. Deprecation.warn must be called HERE, not from a helper.
      if LEGACY_KEYS.include?(name)
        Deprecation.warn("tags['#{name}']", "vorbis_comment.#{name}")
        return @source.vorbis_comment&.public_send(name)
      end

      nil
    end

    def all(name)
      pairs_for(name).map { |_i, _n, v| v }
    end

    def key?(name)
      !pairs_for(name).empty?
    end
    alias has_key? key?
    alias include? key?
    alias member? key?

    def keys
      seen = {}
      entries.each_with_object([]) do |(_i, name, _v), out|
        folded = fold(name)
        next if seen[folded]

        seen[folded] = true
        out << name
      end
    end

    def values
      keys.map { |k| all(k).join(', ') }
    end

    def size
      keys.size
    end
    alias length size

    def empty?
      keys.empty?
    end

    def fetch(name, *default)
      if default.size > 1
        raise ArgumentError, "wrong number of arguments (#{default.size + 1} for 1..2)"
      end

      return all(name).join(', ') if key?(name)
      return yield(name) if block_given?
      return default.first unless default.empty?

      raise KeyError.new("key not found: #{name.inspect}", receiver: self, key: name)
    end

    def each
      return enum_for(:each) unless block_given?

      keys.each { |k| yield k, all(k).join(', ') }
      self
    end
    alias each_pair each

    def to_h
      keys.to_h { |k| [k, all(k).join(', ')] }
    end

    def inspect
      to_h.inspect
    end

    def pretty_print(q)
      q.pp(to_h)
    end

    # ---- writes ------------------------------------------------------

    def add(name, value)
      name  = check_name(name)
      value = check_value(value)
      edit { |raw| raw << "#{name}=#{value}".freeze }
      self
    end

    def []=(name, value)
      if value.nil?
        delete(name)
        return
      end

      name    = check_name(name)
      value   = check_value(value)
      matches = pairs_for(name)

      if matches.empty?
        edit { |raw| raw << "#{name}=#{value}".freeze }
      else
        first_i, stored_name, = matches.first
        extras = matches.drop(1).map(&:first)
        edit do |raw|
          raw[first_i] = "#{stored_name}=#{value}".freeze
          extras.reverse_each { |i| raw.delete_at(i) }
        end
      end
    end

    def delete(name, value = nil)
      matches = pairs_for(name)
      unless value.nil?
        value   = check_value(value)
        matches = matches.select { |_i, _n, v| v == value }
      end
      return [] if matches.empty? # never creates a block or marks dirty

      removed = matches.map { |_i, _n, v| v }
      indexes = matches.map(&:first)
      edit { |raw| indexes.reverse_each { |i| raw.delete_at(i) } }
      removed
    end

    private

    # Derived on every call: [[raw_index, name, value], ...] for well-formed entries.
    def entries
      block = @source.vorbis_comment
      return [] unless block

      block.comment.each_with_index.filter_map do |raw, i|
        eq = raw.index('=') # split on the FIRST '=' only
        [i, raw[0...eq], raw[(eq + 1)..]] if eq&.positive?
      end
    end

    def pairs_for(name)
      wanted = fold(name.to_s)
      entries.select { |_i, n, _v| fold(n) == wanted }
    end

    # ASCII-only case folding; .b means invalid bytes can never raise.
    def fold(str)
      str.b.downcase
    end

    def edit(&block)
      @source.ensure_vorbis_comment.modify_comments!(&block)
    end

    def check_name(name)
      name = name.to_s
      unless name.ascii_only? && NAME_RE.match?(name)
        raise Error, "invalid tag name: #{name.inspect}"
      end

      name
    end

    def check_value(value)
      raise Error, "tag value must be a String, got #{value.class}" unless value.is_a?(String)

      v = value.dup
      v.force_encoding(Encoding::UTF_8) if v.encoding == Encoding::BINARY
      v = v.encode(Encoding::UTF_8) unless v.encoding == Encoding::UTF_8
      raise Error, 'tag value is not valid UTF-8' unless v.valid_encoding?

      v
    rescue EncodingError
      raise Error, 'tag value cannot be converted to UTF-8'
    end
  end
end
