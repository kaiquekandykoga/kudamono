# frozen_string_literal: true

require_relative "layout"
require_relative "scrollbar"

module Kudamono
  module Widgets
    # Children stacked top to bottom.
    class Vertical < Layout
      # Set for a named list that scrolls: where the last draw left it, as the index
      # of the first child in sight and the number of its rows that were cut off.
      attr_writer :position

      # `scroll_to` is the index of a child to keep in sight when the content overflows.
      # `scrollbar:` shows where in the content the area is.
      def initialize(scroll_to: nil, scrollbar: nil, **options)
        super(**options)
        unless [true, false, nil].include?(scrollbar)
          raise ArgumentError, "invalid scrollbar #{scrollbar.inspect}"
        end

        @scrollbar = scrollbar
        @scroll_to = scroll_to && child_index(scroll_to)
        # The index, among all of a counted list, of the first child that was built.
        @first = 0
        # How many children a counted list has; nil for any other.
        @count = nil
      end

      # Which of `count` children can be in sight on a screen of `rows` rows, each
      # child taking at least one. Only those are then added, so scroll_to becomes
      # the place among them.
      def window(count, rows)
        target = @scroll_to && count.positive? ? @scroll_to.clamp(0, count - 1).floor : 0
        built = [target - rows + 1, 0].max...[target + rows, count].min
        @scroll_to &&= target - built.begin
        @partial = built.size < count
        @count = count
        @first = built.begin
        built
      end

      def remembers_position? = !!(key && @scroll_to)

      def counted? = !@count.nil?

      def index_of(child) = @first + super

      def child_at(index) = (super(index - @first) if index >= @first)

      private

      # Whether the children keep their real heights, however high the area is. One with
      # a bar and no child to keep in sight, as with no selection, shows its top.
      def overflows? = !!(@scroll_to || @scrollbar)

      def child_index(value)
        index = number(:scroll_to, value)
        index.respond_to?(:nan?) && index.nan? ? 0 : index
      end

      # The column that a bar without a border takes, also while the content fits, so
      # that nothing reflows when it no longer does.
      def bar_column = @scrollbar && !@border ? 1 : 0

      def content_width(max) = super([max - bar_column, 0].max) + bar_column

      def content_height(width) = super([width - bar_column, 0].max)

      def draw(canvas, rect)
        @extent = @bar = nil
        super
        draw_scrollbar(canvas, rect) if @extent
      end

      def draw_scrollbar(canvas, rect)
        above, total, visible = @extent
        length = @border ? rect.height - 2 : visible
        return unless total > visible && length.positive?

        x = rect.x + rect.width - 1 - (@border ? 0 : @inset)
        @bar = Scrollbar.new(x, rect.y + (@border ? 1 : @inset), length, above, visible, total)
        thumb = @border == BORDERS[:thick].chars ? "█" : "┃"
        @bar.draw(canvas, style, thumb: thumb, track: !@border)
      end

      # The area for the children, beside the column of the bar.
      def beside_bar(rect) = bar_column.zero? ? rect : rect.with(width: rect.width - bar_column)

      # Takes note of where in the content the area is, for the bar. A row that was not
      # built counts as one, with its gap.
      def measure(offset, heights, gap, visible)
        return unless @scrollbar

        row = 1 + gap
        content = heights.sum + between(heights.size, gap)
        @extent = [offset + (@first * row), content + ((@first + unbuilt_after) * row), visible]
      end

      def unbuilt_after = @count ? @count - @first - children.size : 0

      def inner_width(max) = children.map { |child| shown_width(child, max) }.max || 0

      def inner_height(width)
        parts = placed(:height)
        naturals = parts.map { |child| height_of(child, width) }
        shared_size(naturals, :height) + gaps(parts)
      end

      # Its own height, which a hidden child keeps as a spacer.
      def height_of(child, width) = child.height || shown_height(child, child.width_in(width))

      def draw_children(canvas, rect)
        rect = beside_bar(rect)
        return if rect.width.zero?

        heights = heights_within(rect)
        # A gap as high as the area already hides the neighbours, and an endless one
        # would leave no number to draw at.
        gap = overflows? ? [@gap, rect.height].min : @gap
        offset = scroll(heights, rect.height, gap)
        measure(offset, heights, gap, rect.height)
        top = rect.y - offset
        placed(:height).zip(heights) do |child, height|
          child.render(canvas, Rect.new(rect.x, top, child.width_in(rect.width), height))
          top += height + gap
        end
      end

      # Scrolling needs the real heights; otherwise a child gets only the room left,
      # so that it can scroll or close its border itself.
      def heights_within(rect)
        heights = share(rect.height, :height) { |child| height_of(child, rect.width) }
        return limit_heights(heights, rect.height) unless overflows?

        # An endless height, the child's own or from inside it, means the visible area.
        heights.map { |height| height.finite? ? height : rect.height }
      end

      # Room is kept for fixed and minimum heights. Children that were not built can't
      # have it, and a list too long for its area keeps none, so neither does part of one.
      def limit_heights(heights, total)
        parts = @partial ? [] : placed(:height)
        limit(heights, total, @gap, parts.map(&:height), parts.map(&:min_height))
      end

      # How far to move the children up to show the one asked for, from its start
      # if it is taller than the area.
      def scroll(heights, visible, gap)
        return 0 unless @scroll_to && !heights.empty?

        top, height = target_span(heights, gap)
        needed = (top + height - visible).clamp(0, top)
        @position ? resume(heights, visible, gap, needed..top) : needed
      end

      # Where the child asked for starts, and its height. One that takes no part is
      # where the child before it ends.
      def target_span(heights, gap)
        target = @scroll_to.clamp(0, children.size - 1).floor
        index = placed_before(target)
        above = heights.take(index).sum
        return [above + between(index, gap), 0] if left_out?(children[target], :height)

        [above + between(index + 1, gap), heights[index]]
      end

      # How many of the children before the one at `index` take part.
      def placed_before(index) = children.take(index).count { |child| !left_out?(child, :height) }

      # As near to where the last draw left the list as `range`, the offsets that
      # show the target, allows without leaving room below the last child.
      def resume(heights, visible, gap, range)
        content = heights.sum + between(heights.size, gap)
        highest = [range.end, [content - visible, range.begin].max].min
        offset = (remembered(heights, gap) || range.begin).clamp(range.begin, highest)
        remember(heights, gap, offset)
        offset
      end

      # The offset last left, nil for none. A child that was not built this time is
      # before all the offsets that will do, or after them.
      def remembered(heights, gap)
        first = @position[:first] or return
        index = first - @first
        return 0 if index.negative?
        return Float::INFINITY if index >= children.size

        above = placed_before(index)
        heights.take(above).sum + between(above + 1, gap) + @position[:cut]
      end

      def remember(heights, gap, offset)
        index = start = 0
        while index < heights.size - 1 && start + heights[index] + gap <= offset
          start += heights[index] + gap
          index += 1
        end
        # The index among all children, so that hiding others does not change it.
        @position[:first] = @first + children.index(placed(:height)[index])
        @position[:cut] = offset - start
      end
    end
  end
end
