# frozen_string_literal: true

require_relative "focus_spot"
require_relative "scroll_state"
require_relative "scrolled"
require_relative "vertical"

module Kudamono
  module Widgets
    # A named vertical that the user scrolls row by row. With `scroll: :end` it
    # follows the end of its content while left there.
    class ScrollingVertical < Vertical
      include Scrolled

      # The rows that a turn of the wheel moves.
      WHEEL = 3

      def initialize(scroll:, scroll_to: nil, **options)
        super(**options)
        raise ArgumentError, "invalid scroll #{scroll.inspect}" unless [true, :end].include?(scroll)
        raise ArgumentError, "scroll and scroll_to can't be used together" if scroll_to

        @sticky = scroll == :end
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
        around = @position.delete(:around)
        built = around ? near(around, count, rows) : state.window(count, rows, @sticky, @position, gap: @gap)
        @count = count
        @first = built.begin
        built
      end

      # Whether rows are yet to be built before those that are, for a `step` of 1,
      # or after them.
      def unbuilt?(step) = step.positive? ? @first.positive? : unbuilt_after.positive?

      # Whether the next build, on a screen of `rows` rows, has other rows than this
      # one, as after a draw that scrolled.
      def outdated?(rows) = counted? && next_window(rows) != built

      # Has the next build, and only that one, make the rows within a screen of `rows` rows
      # of `child`, without moving the list; nil if they are all there already.
      def build_around(child, rows)
        return unless counted?

        index = index_of(child)
        @position[:around] = index unless built.cover?(near(index, @count, rows))
      end

      # Has the next draw follow the cursor of the widget with that key.
      def follow(key) = state.follow(key)

      def note_focus(key) = state.note_focus(key)

      def refocus = state.refocus

      def recall(key) = state.recall(key)

      def forget_aside = state.forget_aside

      # Places the list at `child` if the next build wouldn't make it.
      def keep_built(child, rows)
        return unless counted?

        index = index_of(child)
        state.place(index, @position) unless next_window(rows).cover?(index)
      end

      def takes?(key) = super || (ScrollState::KEYS.include?(key) && state.moves?(key))

      def handle(pressed, move = pressed) = super(pressed) || scroll(move)

      # Its own `keys:` see the wheel as the key, but it goes further than one.
      def wheel(pressed) = handle(pressed, pressed == :up ? -WHEEL : WHEEL)

      def bar_at?(x, y) = !!@bar&.cover?(x, y)

      # A press on the thumb of the bar takes hold of it, and one on the track goes a
      # page that way.
      def click(x, y)
        @position[:held] = nil
        return false unless bar_at?(x, y)

        cell = y - @bar.y - @bar.start
        if cell.negative? || cell >= @bar.size
          state.push(cell.negative? ? :page_up : :page_down)
          @position[:held] = :track
        else
          @position[:held] = cell
        end
        true
      end

      # Moves the list so that the thumb held stays under the pointer.
      def drag(_x, y)
        held = @position[:held] or return false
        drag_thumb(y - @bar.y - held) if @bar && held != :track
        true
      end

      private

      # Nothing for where it is, as a cell of the track stands for several rows.
      def drag_thumb(cell)
        return if cell == @bar.start

        above = @bar.above_at(cell)
        return state.push(:home) if above.zero?
        return state.push(:end) if above >= @bar.total - @bar.visible

        state.push(above - @bar.above)
      end

      # A position that a horizontal of this name left is of no use here.
      def state
        kept = @position[:scroll]
        kept.is_a?(ScrollState) ? kept : (@position[:scroll] = ScrollState.new)
      end

      def built = @first...(@first + children.size)

      def next_window(rows) = state.window(@count, rows, @sticky, @position, gap: @gap)

      def near(index, count, rows) = [index - rows, 0].max...[index + rows + 1, count].min

      def scroll(move) = (move.is_a?(Integer) || ScrollState::KEYS.include?(move)) && state.take(move)

      def draw_children(canvas, rect)
        rect = beside_bar(rect)
        return if rect.width.zero?

        heights = heights_within(rect)
        # As in any scrolling list, a gap as high as the area is as good as endless.
        gap = [@gap, rect.height].min
        offset = offset_within(heights, gap, rect)
        measure(offset, heights, gap, rect.height)
        top = rect.y - offset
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
        # Asked before the moves are made.
        at_rest = state.at_rest?(@sticky)
        offset = state.settle(anchor, max, rect.height, sticky: @sticky)
        spot = focus_spot(heights, gap, rect.width)
        offset = reveal(offset, spot, rect.height, at_rest: at_rest)
        state.seen(!!spot&.in_sight?(offset, rect.height))
        remember(heights, gap, offset) unless heights.empty?
        state.drawn(offset, max, rect.height, before: @first, after: unbuilt_after, sticky: @sticky, gap: gap)
        offset
      end

      def rows_above(index, heights, gap) = heights.take(index).sum + between(index + 1, gap)

      # The offset that shows the focused widget inside, when the focus has moved to
      # it or it was pushed out of sight, or else the row of its cursor, when that has
      # moved or its text changed.
      def reveal(offset, spot, visible, at_rest:)
        # All are asked, as each takes note of what is so now.
        moved = state.focus_moved?(spot&.key)
        typed = state.typed?(spot&.key)
        edited = state.edited?(spot&.edit_mark)
        return offset unless spot

        pushed = !moved && at_rest && state.seen? && !spot.in_sight?(offset, visible)
        return offset unless moved || typed || edited || pushed

        # A higher input is shown by its cursor, unless the focus just came to it.
        whole = (moved || pushed) && !((typed || pushed) && spot.input? && spot.higher_than?(visible))
        rows = (whole ? spot.rows : spot.cursor_rows) or return offset
        return offset if whole && cursor_in_sight?(spot, offset, visible)

        offset_showing(rows, offset, visible)
      end

      # Whether a widget higher than the `visible` rows has its cursor among them, as after
      # a click in it, so that nothing has to move.
      def cursor_in_sight?(spot, offset, visible)
        spot.input? && spot.higher_than?(visible) && offset_showing(spot.cursor_rows, offset, visible) == offset
      end

      # As near to `offset` as shows the `rows` of the content, from their start if they
      # are more than the `visible` ones.
      def offset_showing(rows, offset, visible)
        return offset if rows.begin >= offset && rows.end <= offset + visible

        rows.begin < offset || rows.size >= visible ? rows.begin : rows.end - visible
      end

      # The focused widget below here, if there is one.
      def focus_spot(heights, gap, width)
        placed(:height).each_with_index do |child, index|
          widget = child.enum_for(:each).find(&:focused) or next
          top = rows_above(index, heights, gap)
          return FocusSpot.new(child, widget, top: top, width: width, height: heights[index])
        end
        nil
      end
    end
  end
end
