# frozen_string_literal: true

require_relative "layout"

module Kudamono
  module Widgets
    # Children stacked top to bottom.
    class Vertical < Layout
      # `scroll_to` is the index of a child to keep in sight when the content overflows.
      def initialize(scroll_to: nil, **options)
        super(**options)
        @scroll_to = scroll_to
      end

      private

      def inner_width(max) = children.map { |child| child.natural_width(max) }.max || 0

      def inner_height(width)
        children.sum { |child| child.natural_height(within(child.width, width)) } + gaps
      end

      def draw_children(canvas, rect)
        heights = heights_within(rect)
        top = rect.y - scroll(heights, rect.height)
        children.zip(heights) do |child, height|
          child.render(canvas, Rect.new(rect.x, top, within(child.width, rect.width), height))
          top += height + @gap
        end
      end

      # Scrolling needs the real heights; otherwise a child gets only the room left,
      # so that it can scroll or close its border itself.
      def heights_within(rect)
        heights = share(rect.height, :height) { |child| child.natural_height(within(child.width, rect.width)) }
        @scroll_to ? heights : limit(heights, rect.height, @gap)
      end

      # How far to move the children up to show the one asked for, from its start
      # if it is taller than the area.
      def scroll(heights, visible)
        return 0 unless @scroll_to && !children.empty?

        index = @scroll_to.clamp(0, children.size - 1)
        top = heights.take(index).sum + (@gap * index)
        (top + heights[index] - visible).clamp(0, top)
      end
    end
  end
end
