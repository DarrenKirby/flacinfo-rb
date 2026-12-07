# frozen_string_literal: true

require_relative 'errors'
require_relative 'block_header'

class FlacInfo
  # Block is a superclass that contains the attributes common to all METADATA_BLOCK_DATA blocks, regardless of type.
  class Block
    include Enumerable

    attr_reader :type, :block_size, :source_offset
    attr_writer :owner # :nodoc: set by Stream when a block is parsed or added

    def initialize(header)
      @type          = header.type
      @block_size    = header.block_size
      @source_offset = header.offset # nil for a block created in memory
      @dirty         = false
    end

    def new_block? = @source_offset.nil?
    # a new block is a change by definition
    def dirty?     = @dirty || new_block?

    def offset = @owner ? @owner.offset_of(self) : @source_offset

    # The ONLY place a block reads its old bytes:
    def original_payload(filename)
      raise WriteError, 'block has no original bytes' if new_block?

      File.binread(filename, @block_size, @source_offset)
    end

    def block_name
      self.class::BLOCK_NAME
    end

    def fields
      self.class::FIELDS
    end

    def each
      return enum_for(:each) unless block_given?

      fields.each do |field|
        yield field, public_send(field)
      end
      self
    end

    alias each_pair each

    def to_h
      fields.to_h { |field| [field, public_send(field)] }
    end

    def [](key)
      raise Error, "No such key: #{key}" unless fields.include?(key.to_s)

      public_send(key.to_sym)
    end

    INSPECT_LIMIT = 3

    def inspect
      attrs = fields.map { |f| "#{f}=#{inspect_value(self[f])}" }.join(', ')
      "#<#{self.class} #{attrs}>"
    end

    private

    def inspect_value(value)
      return value.inspect unless value.is_a?(Array) && value.size > INSPECT_LIMIT

      shown = value.first(INSPECT_LIMIT).map(&:inspect).join(', ')
      "[#{shown}, ... #{value.size - INSPECT_LIMIT} more]"
    end

    def read_exact(io, count, what)
      data = io.read(count)
      raise FlacInfo::ReadError, "unexpected end of data reading #{what}" if data.nil? || data.bytesize != count

      data
    end

    def build_block_header(type, size, last)
      # Combine last (1 bit), type (7 bits), and size (24 bits) into a 32-bit integer
      header_int = ((last & 1) << 31) | ((type & 0x7f) << 24) | (size & 0xffffff)

      # Pack the 32-bit integer as a big-endian network byte order string
      [header_int].pack('N')
    rescue StandardError => e
      raise WriteError, "error building block header: #{e.message}"
    end
  end
end
