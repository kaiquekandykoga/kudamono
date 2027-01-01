# frozen_string_literal: true

require_relative "../canvas"
require_relative "horizontal"
require_relative "scroll_columns"
require_relative "scrolled"

module Kudamono
  module Widgets
    # A named horizontal that the user scrolls column by column. Its children are as
    # wide as their content.
    class ScrollingHorizontal < Horizontal
      include Scrolled

      # The columns that a turn of the sideways wheel moves.
      WHEEL = 8
      # As wide as a child can be. Widgets pad to their width, so one as wide as any
      # number can say would take all the memory.
      MAX_WIDTH = 1 << 20

      def remembers_position? = true

      def sideways? = true

      # Where it was left, kept by name. A second one of a name is given none, and
      # starts over with every build.
      def position=(position)
        @position = position || {}
        state
      end

      # Moves that were asked for before it was there.
      def queue(moves) = moves.each { |move| state.push(move) }

      def note_focus(key) = state.note_focus(key)

      def refocus = state.refocus

      def recall(key) = state.recall(key)

      def forget_aside = state.forget_aside

      def takes?(key) = super || (ScrollColumns::KEYS.include?(key) && state.moves?(key))

      def handle(pressed, move = pressed)
        super(pressed) || (ScrollColumns::KEYS.include?(move) && state.take(move))
      end

      # A turn of the sideways wheel, to :left or :right; its `keys:` don't see it.
      def pan(direction) = state.take(direction == :left ? -WHEEL : WHEEL)

      private

      # A position that a list of this name left is of no use here.
      def state
        kept = @position[:scroll]
        kept.is_a?(ScrollColumns) ? kept : (@position[:scroll] = ScrollColumns.new)
      end

      # It scrolls, so it takes no more than it is offered.
      def inner_width(max) = [super, max].min

      # The natural widths, an endless one meaning the `visible` columns. Growing
      # children share what is left of those.
      def widths(visible)
        parts = placed(:width)
        sizes = parts.map do |child|
          width = width_of(child, Float::INFINITY)
          width.finite? ? [width, MAX_WIDTH].min : visible
        end
        weights = parts.map { |child| weight(child, :width) }
        # A minimum can still make a growing child endless.
        flex(parts, sizes, weights, visible - gaps(parts), :width).map { |width| width.finite? ? width : visible }
      end

      def draw_children(canvas, rect)
        parts = placed(:width)
        sizes = widths(rect.width)
        # A gap as wide as the area is as good as endless.
        gap = [@gap, rect.width].min
        left = rect.x - offset_within(parts, sizes, gap, rect)
        parts.zip(sizes) do |child, width|
          child.render(canvas, Rect.new(left, rect.y, width, child.height_in(rect.height)))
          left += width + gap
        end
      end

      def offset_within(parts, sizes, gap, rect)
        before = state.resized(rect.width)
        offset = state.settle([sizes.sum + between(sizes.size, gap) - rect.width, 0].max)
        index, widget = focused_inside(parts)
        changed = state.changed?(widget&.key, widget&.edit_mark)
        return offset unless widget && (changed || before)

        columns = columns_of(widget, parts[index], sizes[index], rect) or return offset
        left = sizes.take(index).sum + between(index + 1, gap)
        columns = (left + columns.begin)...(left + columns.end)
        # A narrower area must not lose what was in sight.
        return offset unless changed || state.in_sight?(columns, before)

        state.show(columns, rect.width)
      end

      # The focused widget below here and the place of the child it is in.
      def focused_inside(parts)
        parts.each_with_index do |child, index|
          widget = child.enum_for(:each).find(&:focused)
          return index, widget if widget
        end
        nil
      end

      # The columns of `widget` to have in sight, counted from the left of its child,
      # which is drawn aside to find them: all of it, or the cursor of a wider input.
      def columns_of(widget, child, width, rect)
        height = child.height_in(rect.height)
        canvas = Canvas.new(width, height, marking: true, drawing: false)
        child.render(canvas, Rect.new(0, 0, width, height))
        area = canvas.rect_of(widget) or return
        return area.x...(area.x + area.width) if !widget.edit_mark || area.width <= rect.width

        column = area.x + widget.cursor_column
        column...(column + widget.cursor_width)
      end
    end
  end
end
