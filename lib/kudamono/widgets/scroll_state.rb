# frozen_string_literal: true

module Kudamono
  module Widgets
    # What a scrolling vertical keeps from one build to the next, and the arithmetic of
    # its offset. A move is a key of KEYS or a number of rows. Moves wait for the next
    # draw, as only that one knows the heights.
    class ScrollState
      KEYS = %i[up down page_up page_down home end].freeze
      JUMPS = %i[home end].freeze
      # A move of more screens than this is not walked through row by row.
      FAR = 4

      def initialize
        @pending = []
        # Whether it was left at the end it follows; nil before the first draw.
        @stuck = nil
        # What the last draw knew: the rows above, those below and the rows of a page.
        @room = nil
        @focus = nil
        @mark = nil
      end

      def push(move)
        # Nothing before a jump makes a difference.
        @pending.clear if JUMPS.include?(move)
        @pending << move
      end

      # Takes the move only if it goes anywhere, so that a key can go further out.
      def take(move)
        return false unless moves?(move)

        push(move)
        true
      end

      # Whether the move goes anywhere, by the last draw and the moves since.
      def moves?(move)
        return false unless @room

        up, down, page = @room
        here = replay(@pending, 0, -up, down, page)
        replay([move], here, -up, down, page) != here
      end

      # The offset to draw at, of 0 to `max`, for a list that was left at `anchor`.
      def settle(anchor, max, visible, sticky:)
        from = follows_end?(sticky) ? max : anchor.clamp(0, max)
        offset = replay(@pending, from, 0, max, page(visible))
        @pending.clear
        offset
      end

      # `before` and `after` count the children that were not built, a row at least each.
      def drawn(offset, max, visible, before:, after:, sticky:)
        @room = [offset + before, max - offset + after, page(visible)]
        @stuck = sticky && after.zero? && offset == max
      end

      # Whether the focus inside is on another widget than at the last draw.
      def focus_moved?(key)
        moved = key && key != @focus
        @focus = key
        moved
      end

      # Whether the `edit_mark` of the focused widget inside has changed since the last
      # draw.
      def edited?(mark)
        edited = mark && @mark && mark != @mark
        @mark = mark
        edited
      end

      # Which of `count` children, each at least a row high, to build: those in sight on a screen
      # of `rows` rows once the moves are made, and a screen more further down: a draw may move
      # to the focus, and Tab goes on from there before the next build. `position` is where the
      # list was left.
      def window(count, rows, sticky, position)
        rows = [rows, 1].max
        anchor, moves = start(count, sticky, position)
        anchor, moves = skip(anchor, moves, count, rows, position) if travel(moves, rows) > FAR * rows
        reach = travel(moves, rows) + rows
        from = [anchor - reach - 1, 0].max
        from...[[anchor + reach + rows + 1, count].min, from].max
      end

      private

      def follows_end?(sticky) = sticky && @stuck != false

      def page(visible) = [visible - 1, 1].max

      def replay(moves, at, low, high, page)
        moves.reduce(at) do |here, move|
          case move
          when :home then low
          when :end then high
          else (here + rows_of(move, page)).clamp(low, high)
          end
        end
      end

      def rows_of(move, page)
        case move
        when :up then -1
        when :down then 1
        when :page_up then -page
        when :page_down then page
        else move
        end
      end

      # The child that the moves go from, and the moves after the last jump.
      def start(count, sticky, position)
        case @pending.first
        when :home then [0, @pending.drop(1)]
        when :end then [count, @pending.drop(1)]
        else [follows_end?(sticky) ? count : [position[:first] || 0, count].min, @pending]
        end
      end

      def travel(moves, page) = moves.sum { |move| rows_of(move, page).abs }

      # Counts a row for each child for all but a screen of a far move, so that only a
      # few screens of children have to be built.
      def skip(anchor, moves, count, rows, position)
        net = moves.sum { |move| rows_of(move, rows) }
        left = net.clamp(-rows, rows)
        anchor = (anchor + net - left).clamp(0, count)
        position[:first] = [anchor, count - 1].min
        position[:cut] = 0
        @stuck = false
        @pending = [left]
        [anchor, @pending]
      end
    end
  end
end
