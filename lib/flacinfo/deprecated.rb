# frozen_string_literal: true

FlacInfoError = FlacInfo::Error
FlacInfoReadError = FlacInfo::ReadError
FlacInfoWriteError = FlacInfo::WriteError

class FlacInfo
  module Deprecation # :nodoc:
    @seen = {}
    @enabled = true

    class << self
      attr_accessor :enabled

      def warn(old, new)
        return unless @enabled
        return if @seen[old]

        @seen[old] = true
        Kernel.warn "#{old} is deprecated and will be removed in FlacInfo 3.0.0; use #{new}",
                    uplevel: 2
      end

      def reset!
        @seen.clear
      end
    end
  end
end
