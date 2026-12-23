# frozen_string_literal: true

require_relative "layout"

module Kudamono
  module Widgets
    # Children stacked top to bottom.
    class Vertical < Layout
      # `scroll_to` is the index of a child to keep in sight when the content overflows.
      def initialize(scroll_to: nil, **options)
        super(**options)
        @scroll_to = scroll_to && child_index(scroll_to)
        # The index, among all of a counted list, of the first child that was built.
        @first = 0
      end

      # Which of `count` children can be in sight on a screen of `rows` rows, each
      # child taking at least one. Only those are then added, so scroll_to becomes
      # the place among them.
      def window(count, rows)
        target = @scroll_to && count.positive? ? @scroll_to.clamp(0, count - 1).floor : 0
        built = [target - rows + 1, 0].max...[target + rows, count].min
        @scroll_to &&= target - built.begin
        @partial = built.size < count
        @first = built.begin
        built
      end

      private

      def index_of(child) = @first + super

      def child_index(value)
        index = number(:scroll_to, value)
        index.respond_to?(:nan?) && index.nan? ? 0 : index
      end

      def inner_width(max) = children.map { |child| shown_width(child, max) }.max || 0

      def inner_height(width)
        naturals = children.map { |child| height_of(child, width) }
        shared_size(naturals, :height) + gaps
      end

      # Its own height, which a hidden child keeps as a spacer.
      def height_of(child, width) = child.height || shown_height(child, within(child.width, width))

      def draw_children(canvas, rect)
        heights = heights_within(rect)
        # A gap as high as the area already hides the neighbours, and an endless one
        # would leave no number to draw at.
        gap = @scroll_to ? [@gap, rect.height].min : @gap
        top = rect.y - scroll(heights, rect.height, gap)
        children.zip(heights) do |child, height|
          child.render(canvas, Rect.new(rect.x, top, within(child.width, rect.width), height))
          top += height + gap
        end
      end

      # Scrolling needs the real heights; otherwise a child gets only the room left,
      # so that it can scroll or close its border itself.
      def heights_within(rect)
        heights = share(rect.height, :height) { |child| height_of(child, rect.width) }
        return limit(heights, rect.height, @gap, fixed_heights) unless @scroll_to

        # An endless height, the child's own or from inside it, means the visible area.
        heights.map { |height| height.finite? ? height : rect.height }
      end

      # The heights to keep room for. Children that were not built can't be, and a
      # list too long for its area keeps room for none, so neither does part of one.
      def fixed_heights = @partial ? [] : children.map(&:height)

      # How far to move the children up to show the one asked for, from its start
      # if it is taller than the area.
      def scroll(heights, visible, gap)
        return 0 unless @scroll_to && !children.empty?

        index = @scroll_to.clamp(0, children.size - 1).floor
        top = heights.take(index).sum + between(index + 1, gap)
        (top + heights[index] - visible).clamp(0, top)
      end
    end
  end
end
