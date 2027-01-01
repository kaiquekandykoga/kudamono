# frozen_string_literal: true

require_relative "input"
require_relative "input_rows"

module Kudamono
  module Widgets
    # A text field of several lines, soft wrapped, which scrolls to the cursor's row.
    class MultilineInput < Input
      # Up and down, which only a text of several lines has, and the step of each.
      ROWS = {
        up: -1, down: 1, shift_up: -1, shift_down: 1,
        ctrl_shift_up: -1, ctrl_shift_down: 1, alt_shift_up: -1, alt_shift_down: 1
      }.freeze

      # To the start and end of the whole text, where Home and End stay in the line.
      TEXT_ENDS = %i[ctrl_home ctrl_end].freeze

      # Up and down only count with a row to go to, as they otherwise go on further.
      def takes?(key)
        step = ROWS[key]
        return selecting?(key) ? !@chars.empty? : row?(moving_rows.row_of(cursor) + step) || super if step

        %i[enter alt_enter shift_enter].include?(key) || TEXT_ENDS.include?(key) || super
      end

      def handle(key)
        take_over_changes
        return up_or_down(key) if ROWS.key?(key)

        handled = case key
                  when :alt_enter, :shift_enter then insert("\n")
                  when :enter then @on_enter ? submit : insert("\n")
                  when *TEXT_ENDS then go(target(key))
                  else super
                  end
        # Only going up and down keeps the column it started from.
        @memory.delete(:column) if handled
        handled
      end

      # The wheel only moves the cursor, where there is a row to move to.
      def wheel(key)
        take_over_changes
        step = ROWS[key]
        row?(moving_rows.row_of(cursor) + step) && move_by_rows(step, selecting: false)
      end

      def cursor_row = rows(@drawn.width).row_of(cursor) - shown_first

      def cursor_column = rows(@drawn.width).column(cursor)

      def click(x, y)
        super.tap { @memory.delete(:column) }
      end

      def drag(x, y)
        super.tap { @memory.delete(:column) }
      end

      def select_word(x, y)
        super.tap { @memory.delete(:column) }
      end

      def select_line(x, y)
        super.tap { @memory.delete(:column) }
      end

      private

      def recall(key) = super.tap { |shown| @memory.delete(:column) if shown }

      def selecting?(key) = key.name.include?("shift_")

      # Recalls where there is no row to move to, though not while selecting.
      def up_or_down(key)
        selecting = selecting?(key)
        move_by_rows(ROWS[key], selecting: selecting) || (!selecting && recall(key))
      end

      # Before the first draw, the rows are the lines of the text.
      def moving_rows = rows(@memory.fetch(:width, Float::INFINITY))

      def row?(row) = row.between?(0, moving_rows.count - 1)

      # False on the first and last rows, so that the key goes on to the bindings,
      # unless selecting, which then goes to the start or the end of the text.
      def move_by_rows(step, selecting:)
        return false if selecting && @chars.empty?

        layout = moving_rows
        row = layout.row_of(cursor) + step
        inside = row?(row)
        selection.clear unless selecting
        return false unless inside || selecting

        column = @memory[:column] || layout.column(cursor)
        position = if inside then layout.position(row, column)
                   else step.negative? ? 0 : @chars.size
                   end
        selecting ? extend_to(position) : go(position)
        @memory[:column] = column
        true
      end

      def line_start
        break_before = @chars.take(cursor).rindex("\n")
        break_before ? break_before + 1 : 0
      end

      def line_break?(index) = @chars[index] == "\n"

      def line_end = (cursor...@chars.size).find { |index| @chars[index] == "\n" } || @chars.size

      # There is no one place for the rest of a suggestion in a text of several lines.
      def suggestions(suggest)
        return [] if super.empty?

        raise ArgumentError, "suggest can't be used with multiline"
      end

      # Kept in lines, as the value is.
      def placeholder_text(text) = text

      # Tabs are part of the text, though drawn as one space.
      def cleaned(value) = Width.clean(value, tabs: true)

      def fitted(entry) = cleaned(entry)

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

      def content_width(max) = [[longest_line, placeholder_width].max + 1, max].min

      # As `placeholder_lines` shows it: only one of several rows keeps the line breaks.
      def placeholder_width
        return Width.of(@placeholder.tr("\n", " ")) if bound_height(height || 1) <= 1

        @placeholder.each_line(chomp: true).map { |line| Width.of(line) }.max || 0
      end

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

      def draw_placeholder(canvas, rect)
        lines = placeholder_lines(rect)
        lines.each.with_index(rect.y) do |line, y|
          canvas.write(rect.x, y, line, style.merge(dim: true))
        end
        draw_cursor(canvas, rect.x, rect.y, Width.clusters(lines.first.to_s)) if focused
      end

      # One row has no room for line breaks, so shows them as spaces.
      def placeholder_lines(rect)
        return [Width.truncate(@placeholder.tr("\n", " "), rect.width)] if rect.height <= 1

        Width.wrap(@placeholder, rect.width).first(rect.height)
      end

      def draw_value(canvas, rect)
        layout = rows(rect.width)
        top = first_row(layout, rect.height)
        draw_rows(canvas, rect, layout, top)
        return unless focused

        draw_selection(canvas, rect, layout, top) if selected
        y = rect.y + layout.row_of(cursor) - top
        draw_cursor(canvas, rect.x + layout.column(cursor), y, rest_of_row)
      end

      # Only of its own row, not the start of the next.
      def rest_of_row
        layout = rows(@drawn.width)
        glyphs[cursor...layout.drawn(layout.row_of(cursor)).end]
      end

      def first_row(layout, height)
        return 0 unless focused

        row = layout.row_of(cursor)
        last = [layout.count - height, 0].max
        held([row - height + 1, 0].max, [row, last].min)
      end

      def shown_first = first_row(rows(@drawn.width), @drawn.height)

      def draw_selection(canvas, rect, layout, top)
        visible_rows(canvas, rect.y, rect.y + [rect.height, layout.count - top].min).each do |y|
          draw_selected_row(canvas, rect, y, layout.drawn(top + y - rect.y))
        end
      end

      def draw_selected_row(canvas, rect, y, row)
        from = [selected.begin, row.begin].max
        to = [selected.end, row.end].min
        return if from > to

        column = glyphs[row.begin...from].sum { |glyph| Width.of_cluster(glyph) }
        text = glyphs[from...to].join
        # A selected line break shows as a cell, if there is room for one.
        text += " " if to == row.end && selected.cover?(to) && glyphs[to] == "\n"
        canvas.write(rect.x + column, y, Width.truncate(text, rect.width - column), inverse)
      end

      def position_at(column, row)
        layout = rows(@drawn.width)
        layout.position((first_row(layout, @drawn.height) + row).clamp(0, layout.count - 1), column)
      end

      # A row further than what is shown, above or below, so that the view follows.
      # Past the right edge is the end of the row.
      def dragged(x, y)
        position = pointed(x, y, beyond: 1)
        return position if x < @drawn.x + @drawn.width

        layout = rows(@drawn.width)
        layout.end_of(layout.row_of(position))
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
