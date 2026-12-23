# frozen_string_literal: true

require_relative "layout"

module Kudamono
  module Widgets
    # Children side by side.
    class Horizontal < Layout
      private

      def inner_width(max)
        parts = placed(:width)
        naturals = parts.map do |child|
          width = width_of(child, max)
          width.finite? ? width : max
        end
        # Sharing never asks for more than there is, unlike the children themselves.
        [[shared_size(naturals, :width) + gaps(parts), max].min, naturals.sum + gaps(parts)].max
      end

      # Its own width, which a hidden child keeps as a spacer.
      def width_of(child, max) = child.width || shown_width(child, max)

      def inner_height(width)
        # A child with no width is not drawn, so its border takes no rows either.
        placed(:width).zip(widths(width)).map { |child, w| w.positive? ? child.natural_height(w) : 0 }.max || 0
      end

      def widths(total)
        sizes = share(total, :width) { |child| width_of(child, total) }
        parts = placed(:width)
        limit(sizes, total, @gap, parts.map(&:width), parts.map(&:min_width))
      end

      def draw_children(canvas, rect)
        left = rect.x
        placed(:width).zip(widths(rect.width)) do |child, width|
          child.render(canvas, Rect.new(left, rect.y, width, child.height_in(rect.height)))
          left += width + @gap
        end
      end
    end
  end
end
