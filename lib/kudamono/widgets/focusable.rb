# frozen_string_literal: true

require_relative "node"

module Kudamono
  module Widgets
    # A widget that receives keys while focused. `key` says which one it is from
    # one view build to the next.
    class Focusable < Node
      attr_reader :key
      attr_accessor :focused

      def initialize(key, **options)
        super(**options)
        @key = key
        @focused = false
      end

      def focusables = hidden? ? [] : [self]
    end
  end
end
