# frozen_string_literal: true

require_relative "focusable"
require_relative "input_history"
require_relative "input_recall"
require_relative "input_selection"
require_relative "kill_buffer"

module Kudamono
  module Widgets
    # A one line text field editing a state string.
    class Input < Focusable
      # The editing keys. These move the cursor, ending a selection,
      MOVES = %i[left right ctrl_left alt_left alt_b ctrl_right alt_right alt_f home ctrl_a end ctrl_e].freeze
      # these move it and select, each as the move it is named after,
      SELECTS = {
        shift_left: :left, shift_right: :right, shift_home: :home, shift_end: :end, ctrl_shift_left: :ctrl_left,
        alt_shift_left: :alt_left, ctrl_shift_right: :ctrl_right, alt_shift_right: :alt_right,
        ctrl_shift_home: :ctrl_home, ctrl_shift_end: :ctrl_end, alt_shift_home: :home, alt_shift_end: :end
      }.freeze
      # and these delete. Besides them: text, pastes, :enter, :ctrl_underscore to undo,
      # :ctrl_y to redo or else yank, :up and :down to recall, :ctrl_c and :ctrl_x to
      # copy and cut.
      DELETES = %i[backspace delete ctrl_k ctrl_u ctrl_w alt_backspace ctrl_backspace alt_delete ctrl_delete].freeze
      # The moves that take in the suggestion when made at the end of the text, all of
      # it or a word.
      ACCEPTS = { right: :all, end: :all, ctrl_e: :all, ctrl_right: :word, alt_right: :word, alt_f: :word }.freeze
      # Readline's names for some of them.
      ALIASES = { ctrl_b: :left, ctrl_f: :right, alt_d: :alt_delete }.freeze
      # Of those, the ones whose text Ctrl+Y puts back.
      KILLS = (DELETES - %i[backspace delete]).freeze
      # The ones that are always of use, for `takes?`.
      EDITING = [:paste, *MOVES, *DELETES].freeze

      # `memory` outlives the widget, which is rebuilt after every event, for as long
      # as the input stays in the view.
      def initialize(key, state:, memory:, field: key, on_enter: nil, copy: nil, placeholder: "", mask: nil,
                     kill: KillBuffer.new, history: nil, suggest: nil,
                     **options)
        super(key.is_a?(String) ? key.to_sym : key, **options)
        @state = state
        @field = field
        @memory = memory
        @on_enter = on_enter
        @copy = copy
        @kill = kill
        @recall = InputRecall.new(memory, history)
        @suggestions = suggestions(suggest)
        @placeholder = placeholder_text(Width.clean(placeholder || ""))
        @mask = mask && mask_glyph(mask)
        @value = cleaned(@state[@field])
        split_value(@value)
        # The cursor belongs to the text it was left in: the app has changed it.
        forget_cursor unless @memory[:value] == @value
        move(cursor)
      end

      # Whether `handle` would use the key as things are, writing nothing to find out.
      def takes?(key)
        key = ALIASES.fetch(key, key)
        case key
        when String then true
        when :enter then !@on_enter.nil?
        when :ctrl_underscore then history.back?
        when :ctrl_y then history.forward? || !@kill.text.nil?
        when :ctrl_c, :ctrl_x then copyable?
        when :up then @recall.older?
        when :down then @recall.newer?
        else SELECTS.key?(key) ? !@chars.empty? : EDITING.include?(key)
        end
      end

      def edit_mark = [cursor, @value]

      # The row and column of the cursor, counted from the top left of what was last drawn.
      def cursor_row = 0

      def cursor_column = Width.of((shown_first...cursor).map { |index| glyph(index) }.join)

      # The wheel scrolls what is around it, rather than recalling over the draft.
      def wheel(_key) = false

      # The columns of the glyph that the cursor is on, as last drawn.
      def cursor_width = Width.of(under_cursor(rest_of_row))

      def handle(key)
        take_over_changes
        key = ALIASES.fetch(key, key)
        return !@chars.empty? && extend_to(target(SELECTS[key])) if SELECTS.key?(key)
        return delete(selected) if selected && DELETES.include?(key)
        return accept(ghost, ACCEPTS[key]) if ACCEPTS.key?(key) && ghost

        case key
        when String then type(cleaned(key))
        when Keys::Paste then paste(cleaned(key.text))
        when :backspace then cursor.zero? || delete((cursor - 1)...cursor, :backspace)
        when :delete then delete(cursor...(cursor + 1), :delete)
        when *KILLS then kill(killed(key))
        when :left then go(selected&.begin || target(key))
        when :right then go(selected&.end || target(key))
        when *MOVES then go(target(key))
        when :ctrl_underscore then restore(history.back(snapshot))
        when :ctrl_y then restore(history.forward(snapshot)) || yank
        when :ctrl_c then copy_out(cut: false)
        when :ctrl_x then copy_out(cut: true)
        when :up, :down then recall(key)
        when :enter then submit
        else false
        end
      end

      # Puts the cursor at the cell clicked, going by what was drawn.
      def click(x, y)
        take_over_changes
        go(pointed(x, y))
      end

      # Moves the cursor to the cell dragged to, selecting from where it was. A cell
      # outside of the input counts as the nearest one in it, or one glyph further than
      # what is shown if it is past either end, so that the view follows.
      def drag(x, y)
        take_over_changes
        extend_to(dragged(x, y))
      end

      # Selects the run of spaces, or of other text, at a cell of the screen, leaving
      # the cursor after it. Dragging on extends from its start.
      def select_word(x, y)
        take_over_changes
        select_span(word_at(pointed(x, y)))
      end

      # Selects the line at a cell, without the line break.
      def select_line(x, y)
        take_over_changes
        move(pointed(x, y))
        select_span(line_start...line_end)
      end

      private

      def select_span(range)
        go(range.begin)
        extend_to(range.end)
      end

      def word_at(position)
        return 0...@chars.size if @mask

        index = position
        # Past the end of a line is its last run.
        index -= 1 if (index == @chars.size || line_break?(index)) && index.positive? && !line_break?(index - 1)
        return index...index if index == @chars.size || line_break?(index)

        kind = space?(@chars[index])
        from = index
        from -= 1 while from.positive? && same_run?(from - 1, kind)
        to = index + 1
        to += 1 while to < @chars.size && same_run?(to, kind)
        from...to
      end

      def same_run?(index, kind) = !line_break?(index) && space?(@chars[index]) == kind

      def line_break?(_index) = false

      def placeholder_text(text) = text.tr("\n", " ")

      def suggestions(suggest)
        case suggest
        when nil, false then return []
        when String then return [suggest]
        when Array then return suggest if suggest.all?(String)
        end
        raise ArgumentError, "suggest needs a String or an Array of them, not #{suggest.inspect}"
      end

      # The glyphs of the suggestion that are not typed yet; nil with none to show. A
      # match is by whole clusters, so that none is split.
      def ghost
        return if @mask || @value.empty? || cursor < @chars.size || selected

        @suggestions.each do |suggestion|
          text = cleaned(suggestion).tr("\n", " ")
          next unless composed(text).start_with?(typed)

          clusters = Width.clusters(text).to_a
          return clusters.drop(@chars.size) if clusters.size > @chars.size && begins_as_typed?(clusters)
        end
        nil
      end

      # Typed keys come composed, but a suggestion, such as a file name, or the value
      # may not be.
      def composed(text) = text.ascii_only? ? text : text.unicode_normalize(:nfc)

      def typed = @typed ||= composed(@value)

      def typed_clusters = @typed_clusters ||= @chars.map { |char| composed(char) }

      def begins_as_typed?(clusters)
        typed_clusters.each_with_index.all? { |char, index| composed(clusters[index]) == char }
      end

      def accept(rest, amount)
        rest = rest.take(next_word_end(rest, 0)) if amount == :word
        edit(@value + rest.join, "")
      end

      # What the value, and what goes into it, may hold.
      def cleaned(value) = Width.clean(value)

      # An entry of the app's as this input holds it.
      def fitted(entry) = cleaned(entry).tr("\n", " ")

      def split_value(text)
        @typed = @typed_clusters = nil
        @chars = Width.clusters(text).to_a
      end

      def forget_cursor
        @memory.delete(:cursor)
        @memory.delete(:first)
        history.clear
        selection.clear
        @recall.stop
      end

      def history = InputHistory.new(@memory)

      def selection = InputSelection.new(@memory)

      # The positions selected, or nil.
      def selected = selection.range(cursor, @chars.size)

      # Where a move goes from the cursor.
      def target(key)
        case key
        when :left then cursor - 1
        when :right then cursor + 1
        when :ctrl_left, :alt_left, :alt_b then previous_word_start
        when :ctrl_right, :alt_right, :alt_f then next_word_end
        when :home, :ctrl_a then line_start
        when :end, :ctrl_e then line_end
        when :ctrl_home then 0
        when :ctrl_end then @chars.size
        end
      end

      def line_start = 0

      def line_end = @chars.size

      # What a killing key removes.
      def killed(key)
        case key
        # At the end of a line, the line break is what there is to delete.
        when :ctrl_k then cursor...(line_end == cursor ? cursor + 1 : line_end)
        when :ctrl_u then line_start...cursor
        when :ctrl_w, :alt_backspace, :ctrl_backspace then previous_word_start...cursor
        else cursor...next_word_end
        end
      end

      # Masked text stays in.
      def kill(range)
        text = @chars[range].join
        @kill.text = text unless @mask || text.empty?
        delete(range)
      end

      def yank
        @kill.text ? insert_cleaned(cleaned(@kill.text)) : false
      end

      # The position at a cell of the screen. The view of an input without focus, which
      # shows the start, is held as it is for the focused one that the cell is of.
      # `beyond` is how many rows above and below the input count as they are.
      def pointed(x, y, beyond: 0)
        column = (x - @drawn.x).clamp(0, [@drawn.width - 1, 0].max)
        row = (y - @drawn.y).clamp(-beyond, [@drawn.height - 1, 0].max + beyond)
        @memory[:first] = shown_first
        position_at(column, row)
      end

      def shown_first = first_shown(@drawn.width)

      def dragged(x, y)
        position = pointed(x, y)
        return position + 1 if x >= @drawn.x + @drawn.width
        return shown_first - 1 if x < @drawn.x

        position
      end

      # The view stays where it was last drawn, moving only as far as the cursor makes it:
      # no further back than `least`, nor on beyond `most`, which it may be on a text,
      # size or cursor that has changed since.
      def held(least, most) = @memory[:first] = (@memory[:first] || least).clamp(least, [least, most].max)

      def cursor = @memory.fetch(:cursor, @chars.size).clamp(0, @chars.size)

      def move(position)
        @memory[:cursor] = position.clamp(0, @chars.size)
        # A copy, as the app may change the state string in place.
        @memory[:value] = @value.dup
        true
      end

      # Moves the cursor on the user's behalf.
      def go(position)
        selection.clear
        history.interrupt
        move(position)
      end

      def extend_to(position)
        selection.start(cursor)
        history.interrupt
        move(position)
      end

      def type(text) = insert_cleaned(text, :type)

      # Takes the place of the selection; nothing to insert leaves that alone.
      def insert(text, kind = nil)
        return true if text.empty?

        range = selected || (cursor...cursor)
        edit(@chars.take(range.begin).join + text, @chars.drop(range.end).join, kind, text)
      end

      def delete(range, kind = nil) = edit(@chars.take(range.begin).join, @chars.drop(range.end).join, kind)

      # Not without a selection, so that Ctrl+C then quits. Masked text stays in.
      def copyable? = !!(selected && @copy && !@mask)

      def copy_out(cut:)
        return false unless copyable?

        range = selected
        @copy.call(@chars[range].join)
        cut ? delete(range) : selection.clear
        true
      end

      def insert_cleaned(text, kind = nil) = insert(text.tr("\n", " "), kind)

      # The break copied along with a line is not part of it.
      def paste(text) = insert_cleaned(text.sub(/(?<!\n)\n+\z/, ""))

      # The app may have changed the state since this widget was made.
      def take_over_changes
        value = cleaned(@state[@field])
        return if value == @value

        @value = value
        split_value(value)
        forget_cursor
        move(@chars.size)
      end

      # A masked text is one word, or the keys would give away where its spaces are.
      def previous_word_start
        return 0 if @mask

        position = cursor
        position -= 1 while position.positive? && space?(@chars[position - 1])
        position -= 1 while position.positive? && !space?(@chars[position - 1])
        position
      end

      def next_word_end(chars = @chars, position = cursor)
        return chars.size if @mask

        position += 1 while position < chars.size && space?(chars[position])
        position += 1 while position < chars.size && !space?(chars[position])
        position
      end

      def space?(char) = char.match?(/\A[[:space:]]+\z/)

      # Replaces the value, leaving the cursor between the two halves.
      def edit(before, after, kind = nil, added = "")
        text = before + after
        unless text == @value
          history.record(snapshot, kind, space: space?(added))
          @recall.stop
          replace(text)
        end
        selection.clear
        move(Width.clusters(before).to_a.size)
      end

      # What undoing goes back to. The value is replaced by each edit, never changed.
      def snapshot = [@value, cursor]

      def restore(step)
        return false unless step

        text, position = step
        replace(text)
        @recall.stop
        selection.clear
        move(position)
      end

      def replace(text)
        # The app may change the string it is given in place.
        @value = text.dup
        @state[@field] = text
        split_value(text)
      end

      # Shows the one submitted before or after; false with nothing that way.
      def recall(key)
        return false unless key == :up ? @recall.older? : @recall.newer?

        entry = key == :up ? @recall.older(@value) : @recall.newer
        kept = @memory[:recall]
        # The draft comes back as it was left. An edit ends a recall, so this one is put back.
        edit(kept ? fitted(entry) : entry, "")
        @memory[:recall] = kept if kept
        true
      end

      def submit
        return false unless @on_enter

        @recall.add(@value.dup) { |newest| fitted(newest) == fitted(@value) } unless @mask
        @recall.stop
        history.interrupt
        @on_enter.call(@value.dup)
        true
      end

      # Never nothing, which would leave the text to be read.
      def mask_glyph(mask)
        chosen = first_visible(Width.clusters(Width.clean(mask)).to_a) unless mask == true
        chosen || "•"
      end

      def glyph(index) = @mask || @chars[index].tr("\t\r\n", " ")

      # Made one at a time, as the text can be far longer than what is drawn of it.
      def glyphs_from(index) = (index...@chars.size).lazy.map { |at| glyph(at) }

      # The glyphs from `first` on that have a chance of being seen in `columns`, each
      # visible one taking at least one of them.
      def fitting(first, columns, count = @chars.size)
        seen = 0
        seeable = glyphs_from(first).take(count)
        seeable.take_while { |glyph| (seen += Width.of(glyph).positive? ? 1 : 0) <= columns }.to_a
      end

      def content_width(max)
        text = Width.of(fitting(0, max).join)
        text += Width.of(ghost.join) if focused && ghost
        [[text, Width.of(@placeholder)].max + 1, max].min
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

        draw_selection(canvas, rect, first) if selected
        column = rect.x + Width.of((first...cursor).map { |index| glyph(index) }.join)
        draw_ghost(canvas, rect, column)
        draw_cursor(canvas, column, rect.y, rest_of_row)
      end

      def draw_ghost(canvas, rect, column)
        text = ghost or return

        room = rect.x + rect.width - column
        canvas.write(column, rect.y, Width.truncate(text.join, room), style.merge(dim: true))
      end

      def rest_of_row = rest_from(cursor)

      # What is shown from `position` on, which after the text is the suggestion.
      def rest_from(position) = (ghost if position == @chars.size) || glyphs_from(position)

      def draw_selection(canvas, rect, first)
        from = [selected.begin, first].max
        column = Width.of(fitting(first, rect.width, from - first).join)
        text = fitting(from, rect.width - column, selected.end - from).join
        canvas.write(rect.x + column, rect.y, Width.truncate(text, rect.width - column), inverse)
      end

      # Only the focused input scrolls.
      def first_shown(columns)
        return 0 unless focused

        # Further on than at the end of the text would leave room unused.
        held(scroll(columns), [cursor, scroll(columns, @chars.size)].min)
      end

      # The position of the cursor on the glyph that covers `column` of the row.
      def position_at(column, _row)
        position = first_shown(@drawn.width)
        while position < @chars.size && (column -= Width.of(glyph(position))) >= 0
          position += 1
        end
        position
      end

      # What the selection, and the cursor outside of one, are drawn in.
      def inverse = style.with(reverse: !style.reverse)

      # Told apart from a selection around or next to it by the underline.
      def draw_cursor(canvas, column, row, rest)
        look = selected ? inverse.with(underline: !style.underline) : inverse
        canvas.write_cursor(column, row, under_cursor(rest), look)
      end

      # A zero width glyph has no cell to show the cursor in.
      def under_cursor(rest) = first_visible(rest) || " "

      def first_visible(glyphs) = glyphs.find { |glyph| Width.of(glyph).positive? }

      # The first glyph to show so that a cursor at `position` fits in `columns`, found
      # from there back.
      def scroll(columns, position = cursor)
        room = columns - Width.of(under_cursor(rest_from(position)))
        first = position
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
