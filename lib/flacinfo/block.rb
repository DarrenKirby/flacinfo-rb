# frozen_string_literal: true

require_relative 'errors'
require_relative 'block_header'

# Block is a superclass that contains the attributes common to all
# METADATA_BLOCK_DATA blocks, regardless of type.
class Block
  include Enumerable
  attr_reader :type, :block_size, :offset, :is_last

  def initialize(header)
    @type       = header.type
    @block_size = header.block_size
    @offset     = header.offset
    @is_last    = header.is_last
    @dirty      = false
  end

  def dirty?
    @dirty
  end

  def block_name
    self.class::BLOCK_NAME
  end

  def fields
    self.class::FIELDS
  end

  def each
    return enum_for(:each) unless block_given?

    self.class::FIELDS.each do |field|
      yield field, public_send(field)
    end
  end

  alias each_pair each

  def to_h
    fields.to_h { |field| [field, public_send(field)] }
  end

  def [](key)
    raise FlacInfo::Error, "No such key: #{key}" unless fields.include?(key)

    public_send(key.to_sym)
  end

  def inspect
    attrs = self.class::FIELDS.map do |field|
      "#{field}=#{self[field].inspect}"
    end.join(', ')

    "#<#{self.class} #{attrs}>"
  end

  private

  def build_block_header(type, size, last)
    # Combine last (1 bit), type (7 bits), and size (24 bits) into a 32-bit integer
    header_int = ((last & 1) << 31) | ((type & 0x7f) << 24) | (size & 0xffffff)

    # Pack the 32-bit integer as a big-endian network byte order string
    [header_int].pack('N')
  rescue StandardError => e
    raise FlacInfoWriteError, "error building block header: #{e.message}"
  end
end
