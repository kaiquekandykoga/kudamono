# frozen_string_literal: true

require_relative "focusable"

module Kudamono
  module Widgets
    # A one line text field editing a state string.
    class Input < Focusable
      # `memory` outlives the widget, which is rebuilt after every event, for as long
      # as the input stays in the view.
      def initialize(key, state:, memory:, on_enter: nil, placeholder: "", mask: nil, **options)
        super(key.to_sym, **options)
        @state = state
        @memory = memory
        @on_enter = on_enter
        @placeholder = Width.clean(placeholder).tr("\n", " ")
        @mask = mask == true ? "•" : mask && mask.to_s.each_grapheme_cluster.first
        @value = Width.clean(@state[@key])
        @chars = @value.grapheme_clusters
        # The cursor belongs to the text it was left in: the app has changed it.
        @memory.delete(:cursor) unless @memory[:value] == @value
        move(cursor)
      end

      def handle(key)
        case key
        when String then insert(key)
        when Keys::Paste then insert(Width.clean(key.text).tr("\n", " "))
        when :backspace then cursor.zero? || edit(@chars[0...(cursor - 1)].join, @chars.drop(cursor).join)
        when :delete then edit(@chars.take(cursor).join, @chars.drop(cursor + 1).join)
        when :ctrl_u then edit("", @chars.drop(cursor).join)
        when :ctrl_w then edit(@chars.take(previous_word_start).join, @chars.drop(cursor).join)
        when :left then move(cursor - 1)
        when :right then move(cursor + 1)
        when :home, :ctrl_a then move(0)
        when :end, :ctrl_e then move(@chars.size)
        when :enter then submit
        else false
        end
      end

      private

      def cursor = @memory.fetch(:cursor, @chars.size).clamp(0, @chars.size)

      def move(position)
        @memory[:cursor] = position.clamp(0, @chars.size)
        # A copy, as the app may change the state string in place.
        @memory[:value] = @value.dup
        true
      end

      def insert(text) = edit(@chars[0...cursor].join + text, @chars.drop(cursor).join)

      def previous_word_start
        position = cursor
        position -= 1 while position.positive? && space?(@chars[position - 1])
        position -= 1 while position.positive? && !space?(@chars[position - 1])
        position
      end

      def space?(char) = char.match?(/\A[[:space:]]+\z/)

      # Replaces the value, leaving the cursor between the two halves.
      def edit(before, after)
        @value = before + after
        @state[@key] = @value
        @chars = @value.grapheme_clusters
        move(before.grapheme_clusters.size)
      end

      def submit
        return false unless @on_enter

        @on_enter.call(@value.dup)
        true
      end

      def glyphs
        @chars.map { |char| @mask || char.tr("\r\n", " ") }
      end

      def content_width(max)
        [[Width.of(glyphs.join), Width.of(@placeholder)].max + 1, max].min
      end

      def content_height(_width) = 1

      def draw(canvas, rect)
        super
        @chars.empty? ? draw_placeholder(canvas, rect) : draw_value(canvas, rect)
      end

      def draw_placeholder(canvas, rect)
        canvas.write(rect.x, rect.y, Width.truncate(@placeholder, rect.width), style.merge(dim: true))
        draw_cursor(canvas, rect.x, rect.y, @placeholder.each_grapheme_cluster.first) if focused
      end

      def draw_value(canvas, rect)
        shown = glyphs
        first = focused ? scroll(shown, rect.width) : 0
        canvas.write(rect.x, rect.y, Width.truncate(shown.drop(first).join, rect.width), style)
        return unless focused

        column = rect.x + Width.of(shown[first...cursor].join)
        draw_cursor(canvas, column, rect.y, shown[cursor])
      end

      def draw_cursor(canvas, column, row, char)
        canvas.write(column, row, char || " ", style.merge(reverse: true))
      end

      # The first glyph to show so that the cursor fits in `columns`.
      def scroll(shown, columns)
        room = columns - (shown[cursor] ? Width.of(shown[cursor]) : 1)
        used = Width.of(shown.take(cursor).join)
        first = 0
        while first < cursor && used > room
          used -= Width.of(shown[first])
          first += 1
        end
        first
      end
    end
  end
end
