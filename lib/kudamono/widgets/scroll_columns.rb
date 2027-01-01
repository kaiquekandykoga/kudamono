# frozen_string_literal: true

module Kudamono
  module Widgets
    # What a scrolling horizontal keeps from one build to the next: the columns left of
    # its area. A move is a key of KEYS or a number of columns. Moves wait for the next
    # draw, as only that one knows the widths.
    class ScrollColumns
      KEYS = %i[left right home end].freeze
      STEP = 4

      def self.move?(move) = move.is_a?(Integer) || KEYS.include?(move)

      def initialize
        @pending = []
        @offset = 0
        # The most columns that can be left of the area; nil before the first draw.
        @max = nil
        # The width of the area at the last draw.
        @visible = nil
        # The focused widget inside and its `edit_mark`, as at the last draw.
        @focus = @mark = nil
        # The one that had the focus before nothing inside had it.
        @aside = nil
      end

      def push(move)
        @pending << move if ScrollColumns.move?(move)
      end

      # Takes the move only if it goes anywhere, so that a key can go further out.
      def take(move)
        return false unless moves?(move)

        push(move)
        true
      end

      def moves?(move)
        return false unless @max

        here = replay(@pending, @offset, @max)
        replay([move], here, @max) != here
      end

      # Takes note of the width of the area. If it is another than at the last draw, and no
      # move waits, gives the columns that were in sight then; else nil. Call before `settle`.
      def resized(visible)
        last, @visible = @visible, visible
        @offset...(@offset + last) if last && last != visible && @pending.empty?
      end

      # The offset to draw at, of 0 to `max`.
      def settle(max)
        @offset = replay(@pending, @offset.clamp(0, max), max)
        @pending.clear
        @max = max
        @offset
      end

      # Moves as little as shows `columns`, from their start if they are more than `visible`.
      # More than that with some of them in sight can't be shown any better.
      def show(columns, visible)
        return @offset if in_sight?(columns, @offset...(@offset + visible))

        to = columns.begin < @offset || columns.size >= visible ? columns.begin : columns.end - visible
        @offset = to.clamp(0, @max)
      end

      # Whether the focus or the edit inside is another than at the last draw, which is
      # then taken note of.
      def changed?(key, mark)
        @aside = @focus if !key && @focus
        moved = !key.nil? && key != @focus
        edited = !mark.nil? && !@mark.nil? && mark != @mark
        @focus = key
        @mark = mark
        moved || edited
      end

      # A widget that was clicked is in sight and must not move from under the pointer.
      def note_focus(key)
        @focus = key
        @mark = nil
      end

      def refocus
        @focus = nil
      end

      def recall(key)
        @focus = key if @aside == key
        @aside = nil
      end

      def forget_aside
        @aside = nil
      end

      # Of `columns` more than the `window` has, some are enough.
      def in_sight?(columns, window)
        return columns.begin < window.end && columns.end > window.begin if columns.size > window.size

        columns.begin >= window.begin && columns.end <= window.end
      end

      private

      def replay(moves, from, max)
        moves.reduce(from) do |here, move|
          case move
          when :home then 0
          when :end then max
          when :left then (here - STEP).clamp(0, max)
          when :right then (here + STEP).clamp(0, max)
          else (here + move).clamp(0, max)
          end
        end
      end
    end
  end
end
