# frozen_string_literal: true

require_relative "../width"

module Kudamono
  module Widgets
    # The rows that a text of several lines takes on screen, soft wrapped to a width.
    # A position is an index into the glyphs, where the cursor can be.
    class InputRows
      # A space that a line can break after, which the no-break ones are not.
      SPACE = /\A[\p{Zs}&&[^\u00A0\u2007\u202F]]/
      private_constant :SPACE

      # `glyphs` are the grapheme clusters as drawn, with "\n" between lines.
      def initialize(glyphs, width)
        @glyphs = glyphs
        @widths = glyphs.map { |glyph| glyph == "\n" ? 0 : Width.of_cluster(glyph) }
        @columns = [width, 1].max
        # The position that each row begins with.
        @starts = [0]
        lay_out
      end

      def count = @starts.size

      def row_of(position) = (@starts.bsearch_index { |start| start > position } || count) - 1

      # The glyphs to draw in a row.
      def drawn(row)
        stop = @starts[row + 1] || @glyphs.size
        stop -= 1 if stop > @starts[row] && @glyphs[stop - 1] == "\n"
        @starts[row]...stop
      end

      # After the last glyph that a row shows: the start of the next one if it is wrapped.
      def end_of(row) = drawn(row).end

      def column(position) = @widths[@starts[row_of(position)]...position].sum

      # The last position in the row that is not beyond `column`.
      def position(row, column)
        at = @starts[row]
        # The end of a wrapped row is the start of the next one.
        last = row + 1 < count ? @starts[row + 1] - 1 : @glyphs.size
        used = 0
        while at < last && used + @widths[at] <= column
          used += @widths[at]
          at += 1
        end
        at
      end

      private

      # Every line needs a free cell after it for the cursor.
      def lay_out
        @used = 0
        @glyphs.each_with_index do |glyph, at|
          glyph == "\n" ? end_line(at) : add(glyph, at)
        end
        start_row(@glyphs.size) if @used >= @columns
      end

      def end_line(at)
        start_row(at) if @used >= @columns
        start_row(at + 1)
      end

      def start_row(at, used = 0)
        @starts << at
        @used = used
        # Where the row can be broken last, with the columns up to there.
        @break = nil
      end

      def add(glyph, at)
        space = glyph.match?(SPACE)
        width = @widths[at]
        # As a label breaks text without spaces.
        @break = [at, @used] if at > @starts.last && Width.break_between?(@glyphs[at - 1], glyph)
        # A space that does not fit starts the next row, so it takes no word with it.
        wrap_word(at) if !space && width.positive? && overflows?(width)
        start_row(at) if overflows?(width) && at > @starts.last
        @used += width
        # A zero width space is there to allow a break, though none that leaves a row empty.
        @break = [at + 1, @used] if space || (glyph == "\u200B" && @used.positive?)
      end

      # Moves the word that is being written to a row of its own.
      def wrap_word(at)
        return unless @break

        position, used = @break
        start_row(position, @used - used) if position <= at
      end

      # One of no width would leave the cursor no cell at the end of a full row.
      def overflows?(width) = @used + width > @columns || (width.zero? && @used >= @columns)
    end
  end
end
