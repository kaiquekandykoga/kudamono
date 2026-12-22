# frozen_string_literal: true

require_relative "node"

module Kudamono
  module Widgets
    # A widget bound to a state key that receives keys while focused.
    class Focusable < Node
      attr_reader :key
      attr_accessor :focused

      # `memory` outlives the widget, which is rebuilt after every event.
      def initialize(key, state:, memory:, on_enter: nil, **options)
        super(**options)
        @key = key.to_sym
        @state = state
        @memory = memory
        @on_enter = on_enter
        @focused = false
      end
    end
  end
end
