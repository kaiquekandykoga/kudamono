# frozen_string_literal: true

require_relative "node"

module Kudamono
  module Widgets
    # A horizontal bar showing a fraction between 0 and 1.
    class Progress < Node
      def initialize(value, **options)
        super(**options)
        value = value.to_f
        @value = value.nan? ? 0.0 : value.clamp(0.0, 1.0)
      end

      private

      def content_width(max) = max
      def content_height(_width) = 1

      def draw(canvas, rect)
        filled = (@value * rect.width).round
        bar = ("█" * filled) + ("░" * (rect.width - filled))
        rect.height.times { |row| canvas.write(rect.x, rect.y + row, bar, style) }
      end
    end
  end
end
