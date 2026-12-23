# frozen_string_literal: true

require_relative "input"
require_relative "input_rows"

module Kudamono
  module Widgets
    # A text field of several lines, soft wrapped, which scrolls to the cursor's row.
    class MultilineInput < Input
      # Up and down count, though on the first and last rows they go on further.
      def takes?(key) = %i[up down enter alt_enter shift_enter].include?(key) || super

      def handle(key)
        take_over_changes
        return move_by_rows(-1) if key == :up
        return move_by_rows(1) if key == :down

        handled = case key
                  when :alt_enter, :shift_enter then insert("\n")
                  when :enter then @on_enter ? submit : insert("\n")
                  when :home, :ctrl_a then go(line_start)
                  when :end, :ctrl_e then go(line_end)
                  when :ctrl_u then edit(@chars.take(line_start).join, @chars.drop(cursor).join)
                  else super
                  end
        # Only going up and down keeps the column it started from.
        @memory.delete(:column) if handled
        handled
      end

      def click(x, y)
        super.tap { @memory.delete(:column) }
      end

      private

      # False on the first and last rows, so that the key goes on to the bindings.
      def move_by_rows(step)
        # Before the first draw, the rows are the lines of the text.
        layout = rows(@memory.fetch(:width, Float::INFINITY))
        row = layout.row_of(cursor) + step
        return false unless row.between?(0, layout.count - 1)

        column = @memory[:column] || layout.column(cursor)
        go(layout.position(row, column))
        @memory[:column] = column
        true
      end

      def line_start
        break_before = @chars.take(cursor).rindex("\n")
        break_before ? break_before + 1 : 0
      end

      def line_end = (cursor...@chars.size).find { |index| @chars[index] == "\n" } || @chars.size

      def insert_cleaned(text, kind = nil) = insert(text, kind)

      def paste(text) = insert(text)

      def forget_cursor
        super
        @memory.delete(:column)
      end

      def split_value(text)
        super
        @glyphs = nil
        @rows = {}
      end

      def glyph(index) = @chars[index] == "\n" ? "\n" : super

      def glyphs = @glyphs ||= Array.new(@chars.size) { |index| glyph(index) }

      # Laying out takes long for a long text, so it is done once for each width.
      def rows(width) = @rows[width] ||= InputRows.new(glyphs, width)

      def content_width(max) = [[longest_line, Width.of(@placeholder)].max + 1, max].min

      def longest_line
        line = 0
        glyphs.reduce(0) do |longest, glyph|
          line = glyph == "\n" ? 0 : line + Width.of_cluster(glyph)
          [longest, line].max
        end
      end

      def content_height(width) = rows(width).count

      def draw(canvas, rect)
        # Up and down move by the rows as they were last drawn.
        @memory[:width] = rect.width
        super
      end

      def draw_value(canvas, rect)
        layout = rows(rect.width)
        cursor_row = layout.row_of(cursor)
        top = first_row(layout, rect.height)
        draw_rows(canvas, rect, layout, top)
        return unless focused

        rest = glyphs[cursor...layout.drawn(cursor_row).end]
        draw_cursor(canvas, rect.x + layout.column(cursor), rect.y + cursor_row - top, rest)
      end

      def first_row(layout, height) = focused ? [layout.row_of(cursor) - height + 1, 0].max : 0

      def position_at(column, row)
        layout = rows(@drawn.width)
        layout.position([first_row(layout, @drawn.height) + row, layout.count - 1].min, column)
      end

      def draw_rows(canvas, rect, layout, top)
        bottom = rect.y + [rect.height, layout.count - top].min
        visible_rows(canvas, rect.y, bottom).each do |y|
          text = glyphs[layout.drawn(top + y - rect.y)].join
          canvas.write(rect.x, y, Width.truncate(text, rect.width), style)
        end
      end
    end
  end
end
