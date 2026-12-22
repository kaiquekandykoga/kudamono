# frozen_string_literal: true

require_relative "layout"

module Kudamono
  module Widgets
    # Children side by side.
    class Horizontal < Layout
      private

      def inner_width(max) = children.sum { |child| child.natural_width(max) } + gaps

      def inner_height(width)
        children.zip(widths(width)).map { |child, w| child.natural_height(w) }.max || 0
      end

      def widths(total)
        limit(share(total, :width) { |child| child.natural_width(total) }, total, @gap)
      end

      def draw_children(canvas, rect)
        left = rect.x
        children.zip(widths(rect.width)) do |child, width|
          height = [child.height || rect.height, rect.height].min
          child.render(canvas, Rect.new(left, rect.y, width, height))
          left += width + @gap
        end
      end
    end
  end
end
