# frozen_string_literal: true

require_relative "scroll_state"
require_relative "vertical"

module Kudamono
  module Widgets
    # A named vertical that the user scrolls row by row. With `scroll: :end` it
    # follows the end of its content while left there.
    class ScrollingVertical < Vertical
      # The rows that a turn of the wheel moves.
      WHEEL = 3

      def initialize(scroll:, scroll_to: nil, **options)
        super(**options)
        raise ArgumentError, "invalid scroll #{scroll.inspect}" unless [true, :end].include?(scroll)
        raise ArgumentError, "scroll and scroll_to can't be used together" if scroll_to

        @sticky = scroll == :end
        # How many children a counted list has; nil for any other.
        @count = nil
      end

      def remembers_position? = true

      # Where it was left, kept by name, and the state of its scrolling in there.
      # A second list of a name is given none, and starts over with every build.
      def position=(position)
        super(position || {})
        state
      end

      # Moves that were asked for before it was there.
      def queue(moves) = moves.each { |move| state.push(move) }

      def window(count, rows)
        built = state.window(count, rows, @sticky, @position, gap: @gap)
        @count = count
        @first = built.begin
        built
      end

      def takes?(key) = super || (ScrollState::KEYS.include?(key) && state.moves?(key))

      def handle(pressed, move = pressed) = super(pressed) || scroll(move)

      # Its own `keys:` see the wheel as the key, but it goes further than one.
      def wheel(pressed) = handle(pressed, pressed == :up ? -WHEEL : WHEEL)

      private

      def state = @position[:scroll] ||= ScrollState.new

      def scroll(move) = (move.is_a?(Integer) || ScrollState::KEYS.include?(move)) && state.take(move)

      def draw_children(canvas, rect)
        heights = heights_within(rect)
        # As in any scrolling list, a gap as high as the area is as good as endless.
        gap = [@gap, rect.height].min
        top = rect.y - offset_within(heights, gap, rect)
        placed(:height).zip(heights) do |child, height|
          child.render(canvas, Rect.new(rect.x, top, child.width_in(rect.width), height))
          top += height + gap
        end
      end

      # The natural heights, an endless one meaning the visible area.
      def heights_within(rect)
        heights = share(rect.height, :height) { |child| height_of(child, rect.width) }
        heights.map { |height| height.finite? ? height : rect.height }
      end

      # How many rows of the content are above the area.
      def offset_within(heights, gap, rect)
        max = [heights.sum + between(heights.size, gap) - rect.height, 0].max
        anchor = (remembered(heights, gap) unless heights.empty?) || 0
        offset = state.settle(anchor, max, rect.height, sticky: @sticky)
        offset = reveal(offset, heights, gap, rect)
        remember(heights, gap, offset) unless heights.empty?
        unbuilt = @count ? @count - @first - children.size : 0
        state.drawn(offset, max, rect.height, before: @first, after: unbuilt, sticky: @sticky, gap: gap)
        offset
      end

      # The offset that shows the focused widget inside, when the focus has moved to
      # it, or else the row of its cursor, when that has moved or its text changed.
      def reveal(offset, heights, gap, rect)
        index, widget = focused_inside
        # Both are asked, as each takes note of what is so now.
        moved = state.focus_moved?(widget&.key)
        edited = state.edited?(widget&.edit_mark)
        return offset unless moved || edited

        child = placed(:height)[index]
        canvas = drawn_aside(child, rect.width, heights[index])
        area = (moved ? canvas.area_of(widget) : cursor_area(canvas, widget)) or return offset
        above = heights.take(index).sum + between(index + 1, gap)
        return offset if moved && cursor_in_sight?(canvas, widget, offset, above, rect.height)

        offset_showing(area, offset, above, rect.height)
      end

      # Whether a widget higher than the `visible` rows has its cursor among them, as after
      # a click in it, so that nothing has to move.
      def cursor_in_sight?(canvas, widget, offset, above, visible)
        return false unless widget.edit_mark && canvas.area_of(widget).height > visible

        offset_showing(cursor_area(canvas, widget), offset, above, visible) == offset
      end

      # As near to `offset` as shows the `area` of a child that starts `above` rows
      # down, from its start if it is higher than the `visible` rows.
      def offset_showing(area, offset, above, visible)
        top = above + area.y
        bottom = top + area.height
        return offset if top >= offset && bottom <= offset + visible

        top < offset || area.height >= visible ? top : bottom - visible
      end

      # The row with the cursor, if the widget is in sight within the child.
      def cursor_area(canvas, widget)
        return unless canvas.area_of(widget)

        rect = canvas.rect_of(widget)
        Rect.new(rect.x, rect.y + widget.cursor_row, rect.width, 1)
      end

      # The focused widget below here, after the place of the child that holds it.
      def focused_inside
        placed(:height).each_with_index do |child, index|
          found = child.enum_for(:each).find(&:focused)
          return index, found if found
        end
        nil
      end

      # All of `child`, drawn aside to find where things are in it.
      def drawn_aside(child, width, height)
        canvas = Canvas.new(width, height, marking: true)
        child.render(canvas, Rect.new(0, 0, child.width_in(width), height))
        canvas
      end
    end
  end
end
