# frozen_string_literal: true

require_relative "layout"

module Kudamono
  module Widgets
    # Children side by side.
    class Horizontal < Layout
      private

      def inner_width(max)
        naturals = children.map { |child| child.natural_width(max) }
        plain = naturals.sum + gaps
        [[shared_width(naturals) + gaps, max].min, plain].max
      end

      # The width at which each growing child's share holds all of its content.
      def shared_width(naturals)
        weights = children.map { |child| child.width || !child.grow.positive? ? 0 : child.grow.rationalize }
        sum = weights.sum
        needed = naturals.zip(weights).filter_map { |natural, w| (natural * sum / w).ceil if w.positive? }
        naturals.zip(weights).sum { |natural, w| w.positive? ? 0 : natural } + (needed.max || 0)
      end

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
