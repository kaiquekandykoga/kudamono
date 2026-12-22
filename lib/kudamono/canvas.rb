# frozen_string_literal: true

require_relative "rect"
require_relative "style"
require_relative "width"

module Kudamono
  # An off-screen grid of styled cells.
  class Canvas
    # A wide character is followed by a continuation cell whose char is "".
    Cell = Data.define(:char, :style)
    PLAIN = Style.new
    BLANK = Cell.new(" ", PLAIN)
    # ASCII cells by style, then character: shared so that diff can tell by identity
    # that most cells have not changed.
    CELLS = {}
    MAX_CACHED_STYLES = 256
    private_constant :CELLS, :MAX_CACHED_STYLES

    attr_reader :width, :height

    def initialize(width, height)
      @width = width
      @height = height
      @rows = Array.new(height) { Array.new(width, BLANK) }
      @clip = Rect.new(0, 0, width, height)
    end

    def write(x, y, text, style = PLAIN)
      text = Width.clean(text).tr("\n", " ")
      return write_ascii(x, y, text, style) if text.ascii_only?

      text.each_grapheme_cluster do |cluster|
        size = Width.of_cluster(cluster)
        next if size.zero?

        place(x, y, cluster, size, style)
        x += size
      end
    end

    def clip(rect)
      previous = @clip
      @clip = previous.intersect(rect)
      yield
    ensure
      @clip = previous
    end

    def to_s
      @rows.map { |row| row.map(&:char).join.rstrip }.join("\n")
    end

    # Escape sequences that turn a screen showing `previous` into this canvas.
    def diff(previous)
      full = previous.nil? || previous.width != width || previous.height != height
      out = +""
      pen = Pen.new(out)
      @rows.each_with_index do |row, y|
        old = previous.rows[y] unless full
        row.each_with_index do |cell, x|
          pen.draw(x, y, cell) if !cell.char.empty? && (full || (!cell.equal?(old[x]) && cell != old[x]))
        end
      end
      out.prepend("\e[0m\e[2J") if full
      out.empty? ? out : out << "\e[0m"
    end

    # Tracks the cursor and style already sent, to skip redundant sequences.
    class Pen
      def initialize(out)
        @out = out
        @x = @y = @style = nil
      end

      def draw(x, y, cell)
        @out << "\e[#{y + 1};#{x + 1}H" unless x == @x && y == @y
        @out << cell.style.to_s unless cell.style == @style
        @out << cell.char
        @style = cell.style
        @y = y
        # Terminals disagree on some wide characters, so move explicitly after one.
        @x = Width.of_cluster(cell.char) == 1 ? x + 1 : nil
      end
    end
    private_constant :Pen

    protected

    attr_reader :rows

    private

    # Every ASCII character is one column, so the clip is worked out only once.
    def write_ascii(x, y, text, style)
      return unless y >= @clip.y && y < @clip.y + @clip.height

      first = [x, @clip.x].max
      last = [x + text.size, @clip.x + @clip.width].min
      return unless first < last

      row = @rows[y]
      cells = cached_cells(style)
      text[first - x, last - first].each_char.with_index(first) do |char, column|
        if row[column].equal?(BLANK) && row[column + 1]&.char != ""
          row[column] = cells[char] ||= Cell.new(char.freeze, style)
        else
          put(column, y, char, style)
        end
      end
    end

    def cached_cells(style)
      CELLS.fetch(style) do
        CELLS.clear if CELLS.size >= MAX_CACHED_STYLES
        CELLS[style] = {}
      end
    end

    def place(x, y, cluster, size, style)
      visible = (x...(x + size)).select { |column| @clip.cover?(column, y) }
      if visible.size == size
        put(x, y, cluster, style)
        put(x + 1, y, "", style) if size == 2
      else
        visible.each { |column| put(column, y, " ", style) }
      end
    end

    def put(x, y, char, style)
      row = @rows[y]
      blank_partner(row, x, continuation: char.empty?)
      # Text without a background of its own keeps the one already painted.
      style = style.with(bg: row[x].style.bg) if style.bg.nil? && row[x].style.bg
      row[x] = Cell.new(char, style)
    end

    def blank_partner(row, x, continuation:)
      row[x - 1] = row[x - 1].with(char: " ") if !continuation && row[x].char.empty?
      row[x + 1] = row[x + 1].with(char: " ") if x + 1 < width && row[x + 1].char.empty?
    end
  end
end
