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
        built = state.window(count, rows, @sticky, @position)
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
        state.drawn(offset, max, rect.height, before: @first, after: unbuilt, sticky: @sticky)
        offset
      end

      # When the focus has moved to a widget in here that is not all in sight, the
      # offset that shows it, from its start if it is higher than the area.
      def reveal(offset, heights, gap, rect)
        index, widget = focused_inside
        return offset unless state.focus_moved?(widget&.key)

        child = placed(:height)[index]
        area = area_within(child, widget, rect.width, heights[index]) or return offset
        top = heights.take(index).sum + between(index + 1, gap) + area.y
        bottom = top + area.height
        return offset if top >= offset && bottom <= offset + rect.height

        top < offset || area.height >= rect.height ? top : bottom - rect.height
      end

      # The focused widget below here, after the place of the child that holds it.
      def focused_inside
        placed(:height).each_with_index do |child, index|
          found = child.enum_for(:each).find(&:focused)
          return index, found if found
        end
        nil
      end

      # Where `widget` is within `child`, found by drawing all of the child aside.
      def area_within(child, widget, width, height)
        canvas = Canvas.new(width, height, marking: true)
        child.render(canvas, Rect.new(0, 0, child.width_in(width), height))
        canvas.area_of(widget)
      end
    end
  end
end
