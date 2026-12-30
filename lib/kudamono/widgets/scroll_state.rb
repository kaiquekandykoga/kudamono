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

      def self.move?(move) = move.is_a?(Integer) || KEYS.include?(move)

      def initialize
        @pending = []
        # Whether it was left at the end it follows; nil before the first draw.
        @stuck = nil
        # What the last draw knew: the rows above, those below and those in sight.
        @room = nil
        @focus = nil
        @mark = nil
        # The widget inside that keys have edited since the last draw.
        @typed = nil
        # Whether the last draw showed the widget with the focus inside.
        @seen = nil
        # The focus, sight and mark from before nothing inside had the focus.
        @aside = nil
      end

      def push(move)
        # One of a horizontal, asked for by name, is none of its moves.
        return unless ScrollState.move?(move)

        # Nothing before a jump makes a difference.
        @pending.clear if JUMPS.include?(move)
        @pending << move
        # What was in sight may rightly be out of it once that is made.
        @aside[1] = false if @aside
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

        up, down, visible = @room
        here = replay(@pending, 0, -up, down, page(visible))
        replay([move], here, -up, down, page(visible)) != here
      end

      # The widget with that key has the focus back from under a layer, so it has not
      # moved, if it is the one that had it before.
      def recall(key)
        @focus, @seen, @mark = @aside if @aside&.first == key
        @aside = nil
      end

      # For when another one is asked for, which is then shown like any.
      def forget_aside
        @aside = nil
      end

      # Takes the widget with that key to have had the focus at the last draw, as what was
      # clicked is in sight and must not move from under the pointer.
      def note_focus(key)
        @focus = key
        @mark = @seen = nil
      end

      # Takes the focus inside to have moved, so that the next draw brings it into sight.
      def refocus
        @focus = nil
      end

      # Notes that keys have edited the widget with that key, whose cursor the next draw
      # is to follow.
      def follow(key)
        @typed = key
      end

      # Whether that was noted for the widget with that key, which the draw then knows.
      def typed?(key)
        typed = key && key == @typed
        @typed = nil
        typed
      end

      # Puts the list where the child at `index` can be seen, without waiting for the moves:
      # at the top of it, or near the bottom for one that was below.
      def place(index, position)
        above = index < (position[:first] || 0)
        position[:first] = above ? index : [index - (@room&.last || 1) + 1, 0].max
        position[:cut] = 0
        @pending.clear
        @stuck = false
      end

      # The offset to draw at, of 0 to `max`, for a list that was left at `anchor`.
      def settle(anchor, max, visible, sticky:)
        from = follows_end?(sticky) ? max : anchor.clamp(0, max)
        offset = replay(@pending, from, 0, max, page(visible))
        @pending.clear
        offset
      end

      # `before` and `after` count the children that were not built, a row and the `gap`
      # at least each.
      def drawn(offset, max, visible, before:, after:, sticky:, gap: 0)
        @room = [offset + (before * (1 + gap)), max - offset + (after * (1 + gap)), visible]
        @stuck = sticky && after.zero? && offset == max
      end

      # Whether the focus inside is on another widget than at the last draw.
      def focus_moved?(key)
        if key then @aside = nil
        elsif @focus then @aside = [@focus, @seen, @mark]
        end
        moved = key && key != @focus
        @focus = key
        moved
      end

      # Whether the next draw has only what changed in the list to go by: nothing was
      # asked of it, and it isn't following its end.
      def at_rest?(sticky) = @pending.empty? && !follows_end?(sticky)

      # Whether the widget with the focus inside, or the cursor of an input, was in
      # sight at the last draw.
      def seen? = !!@seen

      def seen(in_sight)
        @seen = in_sight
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
      def window(count, rows, sticky, position, gap: 0)
        rows = [rows, 1].max
        page = @room ? page(@room.last) : rows
        anchor, moves = start(count, sticky, position)
        if travel(moves, page) > FAR * rows
          anchor, moves = skip(count, [gap, @room&.last || rows].min, page, sticky, position)
        end
        reach = travel(moves, page) + rows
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

      # Counts a row and the gap for each child for all but a page of a far move, so that only
      # a few screens of children have to be built.
      def skip(count, gap, page, sticky, position)
        step = 1 + gap
        content = [(count * step) - gap, 0].max
        # Before a draw the area is unknown, so only what is past all the content is at an end.
        max = [content - (@room&.last || 1), 0].max
        from = follows_end?(sticky) ? max : row_of(position, count, gap)
        here, jump, rest = walk(from, max, page)
        # An end is left to the draw, which knows how far that really is.
        if jump && travel(rest, page) <= FAR * page
          @pending = [jump, *rest]
          return start(count, sticky, position)
        end

        land(here, (here - from).clamp(-page, page), max, step, count, position)
      end

      # The row where the list was left. No more of the first child than its gap is known
      # to be cut off.
      def row_of(position, count, gap)
        ([position[:first] || 0, count].min * (1 + gap)) + [position[:cut] || 0, gap].min
      end

      # Where the moves lead from the row `from`, the last end they ran into, as the key that
      # jumps there, and the moves made since.
      def walk(from, max, page)
        jump, moves = JUMPS.include?(@pending.first) ? [@pending.first, @pending.drop(1)] : [nil, @pending]
        here = { home: 0, end: max }.fetch(jump, from)
        rest = []
        moves.each do |move|
          by = rows_of(move, page)
          if (by.positive? && here + by >= max) || (by.negative? && here + by <= 0)
            jump = by.positive? ? :end : :home
            here = by.positive? ? max : 0
            rest = []
          else
            here += by
            rest << move
          end
        end
        [here, jump, rest]
      end

      # Puts the list `left` rows short of the row `here`, for the draw to move the rest.
      def land(here, left, max, step, count, position)
        anchor, cut = (here - left).divmod(step)
        position[:first] = anchor.clamp(0, [count - 1, 0].max)
        position[:cut] = cut
        @room &&= [here - left, [max - here + left, 0].max, @room.last]
        @stuck = false
        @pending = [left]
        [position[:first], @pending]
      end
    end
  end
end
