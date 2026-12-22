# frozen_string_literal: true

module Kudamono
  # Replays what cursor movement in a text does, so that what a terminal would have shown
  # apart is not read joined, and the other way round. Loaded by width.rb, whose
  # sequences it reads.
  module Motion
    # A cursor movement: CSI with at most one parameter.
    MOVE = /\A(?:\e\[|\u009B)(\d*)([A-Za-z`])\z/
    # What moves to another line without a CSI: ESC and a letter, or the 8-bit ESC D.
    LINE = %W[\eD \eE \u0084].freeze
    SPLIT = /(#{Width::SEQUENCE.source}|\u0084)/
    COLOUR = /\A(?:\e\[|\u009B)[0-9;:]*m\z/
    # Erasing to the end of the line or screen, or so many characters.
    ERASING = /\A(?:\e\[|\u009B)(?:0?[KJ]|(\d*)X)\z/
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
    private_constant :SPLIT, :MOVE, :LINE, :COLOUR, :ERASING, :MAX_REPEATED, :UNPRINTED, :LETTERS, :DRAWINGS, :RUBOUT,
                     :ERASED, :BACKSPACED

    # The text being rebuilt, which knows the column it has reached.
    class Screen
      BREAK = /[\n\v\f\r\u0085\u2028\u2029]/
      UNDRAWN = /[\u0000-\u0007\u000E-\u001F\u007F-\u009F]/
      private_constant :BREAK, :UNDRAWN

      # The most that padding, moving back and repeating add to a text, so that a short
      # hostile one cannot make a huge one.
      MAX_ADDED = 1 << 19
      private_constant :MAX_ADDED

      def initialize
        @text = +""
        # What is not measured yet, which keeps the measuring linear.
        @pending = +""
        @column = 0
        @room = MAX_ADDED
        # The column a carriage return left, and what came since, until it can no longer be
        # taken back. That is held apart, as changing a long text in place rescans all of it.
        @returned = @held = nil
        # Whether a sequence follows what was printed last.
        @kept = false
      end

      # Prints a string over and over, or just once when there is no more room.
      def fill(string, times)
        return if times <= 0

        times = 1 if string.size * times > @room
        @room -= string.size * times
        add(string * times)
      end

      def text
        release
        @text
      end

      # A piece of the text itself, which may end in carriage returns.
      def print(piece)
        return if piece.empty?
        return add(piece) unless piece.end_with?("\r")

        last = piece.rindex(/[^\r]/)
        add(piece[0..last]) if last
        carriage_return
      end

      def carriage_return
        unless @returned
          @returned = column
          @held = +""
        end
        move_cursor("\r")
      end

      # A move to another line, which unlike a carriage return is never taken back.
      def break_line = add("\r")

      # Past the end of a line that was returned to the start of, the text goes on from
      # that end instead.
      def forward(columns)
        target = column + columns
        rejoin if @returned && target >= @returned
        fill(" ", target - column)
      end

      # Going back past the start, or to it over a sequence, is a carriage return.
      def back(columns)
        return carriage_return if columns > column || (@kept && columns == column)

        move_cursor("\b" * columns)
      end

      # A sequence, which takes no column.
      def keep(sequence)
        write(sequence)
        @kept = true
        release unless sequence.match?(COLOUR)
      end

      def column
        return @column if @pending.empty?

        lines = @pending.split(BREAK, -1)
        @column = 0 if lines.size > 1
        advance(lines.last)
        @pending.clear
        @column
      end

      private

      def add(piece)
        release
        move_cursor(piece)
        @kept = false
      end

      def move_cursor(chars)
        write(chars)
        @pending << chars
      end

      def write(chars) = (@held || @text) << chars

      # The carriage return, if any, stays for good.
      def release
        return unless @returned

        @text << @held
        @returned = @held = nil
      end

      # Takes the carriage returns out, along with their effect on the column.
      def rejoin
        @column = @returned
        @pending.clear
        @held.delete!("\r")
        release
      end

      def advance(line)
        line.split("\b", -1).each_with_index do |part, index|
          @column -= 1 if index.positive? && @column.positive?
          @column += Width.of(part.gsub(UNDRAWN, ""))
        end
      end
    end
    private_constant :Screen

    # The two character sets, of which either may be the line drawing one.
    class Charsets
      SHIFTS = /([\u000E\u000F])/
      private_constant :SHIFTS

      def initialize
        @drawing = [false, false]
        @selected = 0
      end

      # Any other designation of a character set ends its line drawing.
      def designate(sequence)
        set = ["\e(", "\e)"].index(sequence[0, 2])
        @drawing[set] = sequence.end_with?("0") && sequence.size == 3 if set
      end

      # The text as the selected sets draw it; shift out and shift in select them.
      def read(piece)
        piece.split(SHIFTS, -1).map { |part| shift(part) }.join
      end

      private

      def shift(part)
        case part
        when "\u000E", "\u000F"
          @selected = part == "\u000E" ? 1 : 0
          part
        else
          @drawing[@selected] ? part.tr(LETTERS, DRAWINGS) : part
        end
      end
    end
    private_constant :Charsets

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
      return text unless ["\e", "\u009B", "\u0084"].any? { |start| text.include?(start) }

      screen = Screen.new
      charsets = Charsets.new
      text.split(SPLIT, -1).each_slice(2) do |piece, sequence|
        piece = charsets.read(piece)
        screen.print(piece)
        next unless sequence

        charsets.designate(sequence)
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

    # The text with what backspaces print over or wipe taken out of it.
    def retype(text)
      return text unless text.include?("\b")

      pieces = text.split(BACKSPACED, -1)
      tail = Tail.new
      index = 0
      while index < pieces.size
        piece, separator = pieces[index, 2]
        index += 2
        tail.print(piece)
        index += put(tail, separator, pieces, index) if separator
      end
      tail.text
    end

    # Puts a separator after the text, or takes back what it covers. Returns how many
    # pieces went with it.
    def put(tail, separator, pieces, index)
      size = separator.size
      covers = separator.start_with?("\b") && tail.reaches?(size)
      wiped = covers && wiped?(separator, pieces, index)
      if wiped || (covers && typed_over?(size, pieces, index))
        tail.take_back(size)
      else
        tail.break_with(separator)
      end
      wiped ? 2 : 0
    end

    # Whether what the backspaces went over is then erased, or blanked and backed over.
    def wiped?(separator, pieces, index)
      following, after = pieces[index, 2]
      size = separator.size
      return erases?(after, size) if following.empty?

      size > 1 && after == separator && following.size == size && following.count(" ") == size
    end

    def erases?(sequence, size)
      match = ERASING.match(sequence.to_s) or return false

      !match[1] || count(match[1]) >= size
    end

    # Only when as much was there before as is printed after, so no more than is
    # covered gets lost. One backspace is left to overstrikes, unless a colour hid it
    # from them.
    def typed_over?(size, pieces, index)
      shown = index
      shown += 2 while pieces[shown].empty? && COLOUR.match?(pieces[shown + 1].to_s)
      return Width.of(pieces[shown]) >= size if size > 1

      shown > index && pieces[shown].match?(/\A[^ ]/)
    end

    # Adds what a sequence does to the text; the sequence itself when that is nothing.
    def move(screen, sequence, before)
      return screen.break_line if LINE.include?(sequence)

      digits, command = MOVE.match(sequence)&.captures
      case command
      when "b" then repeat(screen, count(digits), before, sequence)
      when "A", "B", "E", "F", "e" then screen.break_line
      when "C", "I", "a" then screen.forward(count(digits))
      when "D" then screen.back(count(digits))
      when "G", "`" then to_column(screen, count(digits))
      when "u" then restore(screen, sequence, digits)
      else screen.keep(sequence)
      end
    end

    # Restoring the cursor moves it, and Ansi needs the sequence for the colours.
    def restore(screen, sequence, digits)
      screen.keep(sequence)
      screen.break_line if digits.empty?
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
      return screen.carriage_return if column == 1

      screen.forward(column - 1 - screen.column)
    end

    # A parameter, where missing or 0 is 1, and no more than 255 is heeded.
    def count(digits)
      digits = digits.sub(/\A0+/, "")
      return 1 if digits.empty?

      digits.size > 3 ? 255 : digits.to_i.clamp(1, 255)
    end
  end
end
