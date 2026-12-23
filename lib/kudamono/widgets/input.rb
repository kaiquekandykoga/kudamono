# frozen_string_literal: true

require_relative "focusable"
require_relative "input_history"

module Kudamono
  module Widgets
    # A one line text field editing a state string.
    class Input < Focusable
      # The keys that `handle` acts on, besides typed text and Enter.
      EDITING = %i[
        paste backspace delete ctrl_u ctrl_w alt_backspace ctrl_backspace
        left right ctrl_left alt_left alt_b ctrl_right alt_right alt_f home ctrl_a end ctrl_e
      ].freeze

      # `memory` outlives the widget, which is rebuilt after every event, for as long
      # as the input stays in the view.
      def initialize(key, state:, memory:, field: key, on_enter: nil, placeholder: "", mask: nil, **options)
        super(key.is_a?(String) ? key.to_sym : key, **options)
        @state = state
        @field = field
        @memory = memory
        @on_enter = on_enter
        @placeholder = Width.clean(placeholder || "").tr("\n", " ")
        @mask = mask && mask_glyph(mask)
        @value = Width.clean(@state[@field])
        split_value(@value)
        # The cursor belongs to the text it was left in: the app has changed it.
        forget_cursor unless @memory[:value] == @value
        move(cursor)
      end

      def takes?(key) = key.is_a?(String) || EDITING.include?(key) || (key == :enter && !@on_enter.nil?)

      def handle(key)
        take_over_changes
        case key
        when String then type(Width.clean(key))
        when Keys::Paste then paste(Width.clean(key.text))
        when :backspace
          cursor.zero? || edit(@chars[0...(cursor - 1)].join, @chars.drop(cursor).join, :backspace)
        when :delete then edit(@chars.take(cursor).join, @chars.drop(cursor + 1).join, :delete)
        when :ctrl_u then edit("", @chars.drop(cursor).join)
        when :ctrl_w, :alt_backspace, :ctrl_backspace
          edit(@chars.take(previous_word_start).join, @chars.drop(cursor).join)
        when :left then go(cursor - 1)
        when :right then go(cursor + 1)
        when :ctrl_left, :alt_left, :alt_b then go(previous_word_start)
        when :ctrl_right, :alt_right, :alt_f then go(next_word_end)
        when :home, :ctrl_a then go(0)
        when :end, :ctrl_e then go(@chars.size)
        when :ctrl_underscore then restore(history.back(snapshot))
        when :ctrl_y then restore(history.forward(snapshot))
        when :enter then submit
        else false
        end
      end

      # Puts the cursor at the cell clicked, going by what was drawn.
      def click(x, y)
        take_over_changes
        go(position_at(x - @drawn.x, y - @drawn.y))
      end

      private

      def split_value(text) = @chars = Width.clusters(text).to_a

      def forget_cursor
        @memory.delete(:cursor)
        history.clear
      end

      def history = InputHistory.new(@memory)

      def cursor = @memory.fetch(:cursor, @chars.size).clamp(0, @chars.size)

      def move(position)
        @memory[:cursor] = position.clamp(0, @chars.size)
        # A copy, as the app may change the state string in place.
        @memory[:value] = @value.dup
        true
      end

      # Moves the cursor on the user's behalf.
      def go(position)
        history.interrupt
        move(position)
      end

      def type(text) = insert_cleaned(text, :type)

      def insert(text, kind = nil) = edit(@chars[0...cursor].join + text, @chars.drop(cursor).join, kind, text)

      def insert_cleaned(text, kind = nil) = insert(text.tr("\n", " "), kind)

      # The break copied along with a line is not part of it.
      def paste(text) = insert_cleaned(text.sub(/(?<!\n)\n+\z/, ""))

      # The app may have changed the state since this widget was made.
      def take_over_changes
        value = Width.clean(@state[@field])
        return if value == @value

        @value = value
        split_value(value)
        forget_cursor
        move(@chars.size)
      end

      def previous_word_start
        position = cursor
        position -= 1 while position.positive? && space?(@chars[position - 1])
        position -= 1 while position.positive? && !space?(@chars[position - 1])
        position
      end

      def next_word_end
        position = cursor
        position += 1 while position < @chars.size && space?(@chars[position])
        position += 1 while position < @chars.size && !space?(@chars[position])
        position
      end

      def space?(char) = char.match?(/\A[[:space:]]+\z/)

      # Replaces the value, leaving the cursor between the two halves.
      def edit(before, after, kind = nil, added = "")
        text = before + after
        unless text == @value
          history.record(snapshot, kind, space: space?(added))
          replace(text)
        end
        move(Width.clusters(before).to_a.size)
      end

      # What undoing goes back to. The value is replaced by each edit, never changed.
      def snapshot = [@value, cursor]

      def restore(step)
        return false unless step

        text, position = step
        replace(text)
        move(position)
      end

      def replace(text)
        # The app may change the string it is given in place.
        @value = text.dup
        @state[@field] = text
        split_value(text)
      end

      def submit
        return false unless @on_enter

        @on_enter.call(@value.dup)
        true
      end

      # Never nothing, which would leave the text to be read.
      def mask_glyph(mask)
        chosen = first_visible(Width.clusters(Width.clean(mask)).to_a) unless mask == true
        chosen || "•"
      end

      def glyph(index) = @mask || @chars[index].tr("\r\n", " ")

      # Made one at a time, as the text can be far longer than what is drawn of it.
      def glyphs_from(index) = (index...@chars.size).lazy.map { |at| glyph(at) }

      # The glyphs from `first` on that have a chance of being seen in `columns`, each
      # visible one taking at least one of them.
      def fitting(first, columns)
        seen = 0
        glyphs_from(first).take_while { |glyph| (seen += Width.of(glyph).positive? ? 1 : 0) <= columns }.to_a
      end

      def content_width(max)
        [[Width.of(fitting(0, max).join), Width.of(@placeholder)].max + 1, max].min
      end

      def content_height(_width) = 1

      def draw(canvas, rect)
        @drawn = rect
        super
        @chars.empty? ? draw_placeholder(canvas, rect) : draw_value(canvas, rect)
      end

      def draw_placeholder(canvas, rect)
        canvas.write(rect.x, rect.y, Width.truncate(@placeholder, rect.width), style.merge(dim: true))
        draw_cursor(canvas, rect.x, rect.y, Width.clusters(@placeholder).to_a) if focused
      end

      def draw_value(canvas, rect)
        first = first_shown(rect.width)
        canvas.write(rect.x, rect.y, Width.truncate(fitting(first, rect.width).join, rect.width), style)
        return unless focused

        column = rect.x + Width.of((first...cursor).map { |index| glyph(index) }.join)
        draw_cursor(canvas, column, rect.y, glyphs_from(cursor))
      end

      # Only the focused input scrolls.
      def first_shown(columns) = focused ? scroll(columns) : 0

      # The position of the cursor on the glyph that covers `column` of the row.
      def position_at(column, _row)
        position = first_shown(@drawn.width)
        while position < @chars.size && (column -= Width.of(glyph(position))) >= 0
          position += 1
        end
        position
      end

      def draw_cursor(canvas, column, row, rest)
        canvas.write(column, row, under_cursor(rest), style.with(reverse: !style.reverse))
      end

      # A zero width glyph has no cell to show the cursor in.
      def under_cursor(rest) = first_visible(rest) || " "

      def first_visible(glyphs) = glyphs.find { |glyph| Width.of(glyph).positive? }

      # The first glyph to show so that the cursor fits in `columns`, found from the
      # cursor back.
      def scroll(columns)
        room = columns - Width.of(under_cursor(glyphs_from(cursor)))
        first = cursor
        while first.positive?
          room -= Width.of(glyph(first - 1))
          break if room.negative?

          first -= 1
        end
        first
      end
    end
  end
end
