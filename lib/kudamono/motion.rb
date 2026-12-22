# frozen_string_literal: true

module Kudamono
  # Replays what cursor movement in a text does, so that what a terminal would have shown
  # apart is not read joined, and the other way round. Loaded by width.rb, whose
  # sequences it reads.
  module Motion
    SPLIT = /(#{Width::SEQUENCE.source})/
    # A cursor movement: CSI with at most one parameter.
    MOVE = /\A(?:\e\[|\u009B)(\d*)([A-Za-z])\z/
    # ESC and a letter that move to another line.
    LINE = %W[\eD \eE].freeze
    # Longer characters than this are not repeated, as that would multiply hostile text.
    MAX_REPEATED = 16
    UNPRINTED = /[\u0000-\u001F\u007F-\u009F\u2028\u2029]/
    # The DEC special graphics, which stand in for ` to ~ after "ESC ( 0".
    LETTERS = "`-~"
    DRAWINGS = "◆▒␉␌␍␊°±␤␋┘┐┌└┼⎺⎻─⎼⎽├┤┴┬│≤≥π≠£·"
    # What a shell prints to erase a character, or a wide one.
    RUBOUT = "\u0008\u0008  \u0008\u0008|\u0008 \u0008"
    ERASED = /(#{Width::SEQUENCE.source}|#{RUBOUT}|#{UNPRINTED.source})/
    # What ends a run of plain printed text: sequences, backspaces and other controls.
    BACKSPACED = /(#{Width::SEQUENCE.source}|\u0008+|[\u0000-\u0007\u0009-\u001F\u007F-\u009F\u2028\u2029])/
    private_constant :SPLIT, :MOVE, :LINE, :MAX_REPEATED, :UNPRINTED, :LETTERS, :DRAWINGS, :RUBOUT, :ERASED,
                     :BACKSPACED

    # The text being rebuilt, which knows the column it has reached.
    class Screen
      BREAK = /[\n\v\f\r\u0085\u2028\u2029]/
      UNDRAWN = /[\u0000-\u0007\u000E-\u001F\u007F-\u009F]/
      private_constant :BREAK, :UNDRAWN

      # The most that padding, moving back and repeating add to a text, so that a short
      # hostile one cannot make a huge one.
      MAX_ADDED = 1 << 19
      private_constant :MAX_ADDED

      attr_reader :text

      def initialize
        @text = +""
        # What is not measured yet, which keeps the measuring linear.
        @pending = +""
        @column = 0
        @room = MAX_ADDED
      end

      # Prints a string over and over, or just once when there is no more room.
      def fill(string, times)
        return if times <= 0

        times = 1 if string.size * times > @room
        @room -= string.size * times
        print(string * times)
      end

      def print(piece)
        @text << piece
        @pending << piece
      end

      # A sequence, which takes no column.
      def keep(sequence) = @text << sequence

      def column
        return @column if @pending.empty?

        lines = @pending.split(BREAK, -1)
        @column = 0 if lines.size > 1
        advance(lines.last)
        @pending.clear
        @column
      end

      private

      def advance(line)
        line.split("\b", -1).each_with_index do |part, index|
          @column -= 1 if index.positive? && @column.positive?
          @column += Width.of(part.gsub(UNDRAWN, ""))
        end
      end
    end
    private_constant :Screen

    # Text whose last run of plain characters can still be taken back.
    class Tail
      def initialize
        @text = +""
        @clusters = []
        @columns = 0
      end

      def print(piece)
        Width.clusters(piece) do |cluster|
          @clusters << cluster
          @columns += Width.of_cluster(cluster)
        end
      end

      # Ends the run with something that nothing can reach back over.
      def break_with(separator)
        @text << text_of_run << separator
        @clusters.clear
        @columns = 0
      end

      def reaches?(columns) = @columns >= columns

      # Removes whole characters for at least `columns`, and says how many it removed.
      def take_back(columns)
        taken = 0
        taken += Width.of_cluster(@clusters.pop) while taken < columns && !@clusters.empty?
        @columns -= taken
        taken
      end

      def text = @text + text_of_run

      private

      def text_of_run = @clusters.join
    end
    private_constant :Tail

    module_function

    # The text with its movement sequences turned into what they do.
    def replay(text)
      return text unless text.include?("\e") || text.include?("\u009B")

      screen = Screen.new
      drawing = false
      text.split(SPLIT, -1).each_slice(2) do |piece, sequence|
        piece = piece.tr(LETTERS, DRAWINGS) if drawing
        screen.print(piece)
        next unless sequence

        # Any other designation of the character set ends line drawing.
        drawing = sequence == "\e(0" if sequence.start_with?("\e(")
        move(screen, sequence, piece)
      end
      screen.text
    end

    # The text without the characters that were rubbed out. This goes before overstrikes
    # are read, which would take the end of a rubout for one.
    def erase(text)
      # Every rubout has a space after a backspace, which little other text has.
      return text unless text.include?("\b ")

      tail = Tail.new
      # Columns already removed with a wide character, which its next rubout is for.
      spare = 0
      text.split(ERASED, -1).each_slice(2) do |piece, separator|
        tail.print(piece)
        spare = 0 unless piece.empty?
        next unless separator

        spare = rub_out(tail, separator, spare)
      end
      tail.text
    end

    # Returns the spare columns there are now.
    def rub_out(tail, separator, spare)
      columns = separator.size / 3
      if rubout?(separator) && (spare.positive? || tail.reaches?(1))
        return spare - columns if spare >= columns

        [tail.take_back(columns - spare) - (columns - spare), 0].max
      else
        tail.break_with(separator)
        0
      end
    end

    def rubout?(separator) = separator.size > 1 && separator.start_with?("\b")

    # The text with what several backspaces print over taken out of it.
    def retype(text)
      return text unless text.include?("\b\b")

      pieces = text.split(BACKSPACED, -1)
      tail = Tail.new
      pieces.each_slice(2).with_index do |(piece, separator), index|
        tail.print(piece)
        next unless separator

        if typed_over?(tail, separator, pieces[(2 * index) + 2])
          tail.take_back(separator.size)
        else
          tail.break_with(separator)
        end
      end
      tail.text
    end

    # Only when as much was there before as is printed after, so no more than is
    # covered gets lost.
    def typed_over?(tail, separator, following)
      size = separator.size
      separator.start_with?("\b") && size > 1 && tail.reaches?(size) && Width.of(following.to_s) >= size
    end

    # Adds what a sequence does to the text; the sequence itself when that is nothing.
    def move(screen, sequence, before)
      return screen.print("\r") if LINE.include?(sequence)

      digits, command = MOVE.match(sequence)&.captures
      case command
      when "b" then repeat(screen, count(digits), before, sequence)
      when "B", "E" then screen.print("\r")
      when "C" then screen.fill(" ", count(digits))
      when "D" then screen.fill("\b", count(digits))
      when "G" then to_column(screen, count(digits))
      when "u" then digits.empty? ? screen.print("\r") : screen.keep(sequence)
      else screen.keep(sequence)
      end
    end

    # Only the character that is right before the sequence is repeated.
    def repeat(screen, times, before, sequence)
      tail = before.size > 32 ? before[-32..] : before
      char = tail.each_grapheme_cluster.to_a.last
      return screen.keep(sequence) unless char && repeatable?(char)

      screen.fill(char, times)
    end

    def repeatable?(char) = char.size <= MAX_REPEATED && !char.match?(UNPRINTED) && Width.of(char).positive?

    def to_column(screen, column)
      return screen.print("\r") if column == 1

      screen.fill(" ", column - 1 - screen.column)
    end

    # A parameter, where missing or 0 is 1, and no more than 255 is heeded.
    def count(digits)
      digits = digits.sub(/\A0+/, "")
      return 1 if digits.empty?

      digits.size > 3 ? 255 : digits.to_i.clamp(1, 255)
    end
  end
end
