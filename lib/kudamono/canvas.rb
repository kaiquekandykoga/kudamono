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
    # Where the focused input has its cursor, the style of that cell without it, and the
    # cell as it was written, which tells whether something has covered it since.
    Cursor = Data.define(:x, :y, :style, :cell)

    # Cells by style, then character: shared so that diff can tell by identity that
    # most cells have not changed.
    class CellCache
      MAX_STYLES = 256
      MAX_CELLS = 16_384

      def initialize
        clear
      end

      def for(style)
        @styles.fetch(style) do
          clear if @styles.size >= MAX_STYLES
          @styles[style] = {}
        end
      end

      # `cells` is what `for` gave; after a clear it still works, but is forgotten.
      def add(cells, char, style)
        clear if @size >= MAX_CELLS
        @size += 1
        cells[char] = Cell.new(char.freeze, style)
      end

      private

      def clear
        @styles = {}
        @size = 0
      end
    end
    CELLS = CellCache.new
    private_constant :CellCache, :CELLS

    attr_reader :width, :height

    # A marking canvas also remembers what was drawn where, for `at`. One that isn't
    # `drawing` has no cells, so only the marks come of drawing on it, however high it is.
    def initialize(width, height, marking: false, drawing: true)
      @marks = ([] if marking)
      @drawing = drawing
      @width = width
      @height = height
      @rows = Array.new(drawing ? height : 0) { Array.new(width, BLANK) }
      @clip = Rect.new(0, 0, width, height)
    end

    def drawing? = @drawing

    def write(x, y, text, style = PLAIN)
      return unless drawing?

      text = Width.clean(text).tr("\n", " ")
      return write_narrow(x, y, text, style) if Width.narrow?(text)

      write_clusters(x, y, text, style)
    end

    # Writes the cell that shows the cursor, noting the style it had without one.
    def write_cursor(x, y, text, style = PLAIN)
      return write(x, y, text, style) unless drawing? && @clip.cover?(x, y)

      bare = @rows[y][x].style
      write(x, y, text, style)
      shown = @rows[y][x]
      # A cell of its own, as cells are shared.
      @rows[y][x] = cell = Cell.new(shown.char, shown.style)
      @cursor = Cursor.new(x, y, bare, cell)
    end

    # nil without one, or with something drawn over it.
    def cursor
      @cursor if @cursor && @rows[@cursor.y][@cursor.x].equal?(@cursor.cell)
    end

    # The canvas as it is painted where the terminal's own cursor stands for the one drawn.
    def without_cursor
      spot = cursor or return self
      dup.tap { |canvas| canvas.restyle(spot.x, spot.y, spot.style) }
    end

    # The cells inside `rect` and the clip, for `clear` to put back.
    def snapshot(rect)
      return unless drawing?

      area = @clip.intersect(rect)
      [area, @rows[area.y, area.height].to_a.map { |row| row[area.x, area.width] }]
    end

    # Blanks what is inside `rect` and the clip, backgrounds included, or puts back
    # what a snapshot of a surrounding area holds there.
    def clear(rect, under = nil)
      area = @clip.intersect(rect)
      return if !drawing? || area.width.zero? || area.height.zero?

      (area.y...(area.y + area.height)).each do |y|
        blank_cut_edges(@rows[y], area.x, area.x + area.width)
        @rows[y][area.x, area.width] = under ? restored(under, area, y) : Array.new(area.width, BLANK)
      end
    end

    def clip(rect)
      previous = @clip
      @clip = previous.intersect(rect)
      yield
    ensure
      @clip = previous
    end

    # Whether any cell of `rect` can be written to.
    def shows?(rect)
      area = @clip.intersect(rect)
      drawing? && area.width.positive? && area.height.positive?
    end

    # Says that `node` is what is being drawn in `rect`.
    def mark(node, rect)
      @marks << [node, @clip.intersect(rect), rect] if @marks
    end

    # The last node marked over a cell, which is the one seen there.
    def at(x, y) = @marks&.reverse_each&.find { |_, area| area.cover?(x, y) }&.first

    # Where `node` was drawn, with what was clipped off; nil if it wasn't.
    def rect_of(node) = @marks&.find { |marked, _| marked.equal?(node) }&.last

    # The cells that `node` was seen in; nil if none.
    def area_of(node)
      area = @marks&.find { |marked, _| marked.equal?(node) }&.at(1)
      area if area && area.width.positive? && area.height.positive?
    end

    def style_at(x, y) = @rows[y][x].style

    # The column and row where `text` first is, from the top; nil if it is nowhere.
    def find(text)
      @rows.each_with_index do |row, y|
        line, columns = searchable(row)
        at = -1
        while (at = line.index(text, at + 1))
          return [columns[at], y] if columns[at]
        end
      end
      nil
    end

    def to_s = text_rows.join("\n")

    # The text of each row, without trailing spaces.
    def text_rows = @rows.map { |row| row.map(&:char).join.rstrip }

    # The bytes of each row, to be printed on a line of its own from column 0, with
    # nothing at its end that wouldn't show and no look left on.
    def printed(colours: :full, underlines: false)
      @rows.each_with_index.map do |row, y|
        out = +""
        pen = LinePen.new(out, colours, underlines)
        last = row.rindex { |cell| seen?(cell) }
        row.first(last + 1).each_with_index { |cell, x| pen.draw(x, y, cell) unless cell.char.empty? } if last
        pen.finish if last
        out
      end
    end

    # Escape sequences that turn a screen showing `previous` into this canvas.
    # With `relative:` the cursor has to be on the first row of the canvas, is moved
    # only from there and ends up there again; a canvas with nothing to compare with
    # is then taken to go on a blank area, not on a screen to be cleared.
    def diff(previous, colours: :full, relative: false, underlines: false)
      full = previous.nil? || previous.width != width || previous.height != height
      out = +""
      pen = (relative ? RelativePen : Pen).new(out, colours, underlines)
      old = full ? (Canvas.new(width, height) if relative) : previous
      draw_changes(old, pen)
      out.prepend("\e[0m\e[2J") if full && !relative
      pen.finish unless out.empty?
      out
    end

    # Tracks the cursor and style already sent, to skip redundant sequences.
    class Pen
      # Single characters that not every terminal takes to be wide: the emoji of the
      # first plane and of after Unicode 9, lone regional indicators, and the trigrams
      # and hexagrams, wide only since Unicode 16.
      DOUBTFUL = Regexp.union(
        /[\p{Emoji_Presentation}&&\u0000-\uFFFF]/,
        /[\p{Regional_Indicator}\u2630-\u2637\u268A-\u268F\u4DC0-\u4DFF]/,
        /[\u{1F300}-\u{1FAFF}&&\P{Age=9.0}]/
      )

      def initialize(out, colours, underlines)
        @out = out
        @colours = colours
        @underlines = underlines
        @x = @y = @style = @link = nil
      end

      def draw(x, y, cell)
        move(x, y) unless x == @x && y == @y
        link(cell.style.link)
        @out << cell.style.to_s(@colours, @underlines) unless cell.style == @style
        size = Width.of_cluster(cell.char)
        # Some terminals draw such a cluster in one column, which would leave the second
        # one as it was.
        blank_under(x, y) if size == 2 && (cell.char.length > 1 || cell.char.match?(DOUBTFUL))
        @out << cell.char
        @style = cell.style
        @y = y
        # Terminals disagree on some wide characters, so move explicitly after one.
        @x = size == 1 ? x + 1 : nil
      end

      # Leaves the terminal with no link and no looks on.
      def finish
        link(nil)
        @out << "\e[0m"
      end

      private

      def move(x, y) = @out << "\e[#{y + 1};#{x + 1}H"

      # OSC 8, which holds for what is written after it.
      def link(url)
        return if url == @link

        @out << "\e]8;;#{url}\e\\"
        @link = url
      end

      def blank_under(x, y)
        @out << "  "
        move(x, y)
      end
    end
    # A pen for a canvas whose place on the screen is unknown.
    class RelativePen < Pen
      def initialize(out, colours, underlines)
        super
        @row = 0
      end

      # Parks the cursor on the first row, where the next paint starts from.
      def finish
        super
        @out << "\r"
        @out << "\e[#{@row}A" if @row.positive?
      end

      private

      def move(x, y)
        @out << "\r"
        @out << "\e[#{(y - @row).abs}#{y > @row ? "B" : "A"}" unless y == @row
        @out << "\e[#{x}C" if x.positive?
        @row = y
      end
    end
    # A pen for one row on a line of its own, which only ever moves along it.
    class LinePen < Pen
      private

      def move(x, _y)
        @out << "\r"
        @out << "\e[#{x}C" if x.positive?
      end
    end
    private_constant :Pen, :RelativePen, :LinePen

    protected

    attr_reader :rows

    # Leaves the rows of the canvas that this one is a copy of as they are.
    def restyle(x, y, style)
      @rows = @rows.dup
      @rows[y] = @rows[y].dup
      @rows[y][x] = @rows[y][x].with(style: style)
    end

    private

    # Whether printing the cell would be seen.
    def seen?(cell)
      return true unless cell.char == " "

      style = cell.style
      !!(style.bg || style.reverse || style.underline || style.strike)
    end

    # The row as one string, and the column of each cell by where it starts in it.
    def searchable(row)
      line = +""
      columns = {}
      row.each_with_index do |cell, x|
        next if cell.char.empty?

        columns[line.length] = x
        line << cell.char
      end
      [line, columns]
    end

    # Draws the cells that differ from `old`, or every cell without one.
    def draw_changes(old, pen)
      @rows.each_with_index do |row, y|
        before = old.rows[y] if old
        reach = 0 # the column up to which unchanged cells may have been written over
        row.each_with_index do |cell, x|
          next if cell.char.empty? || !(!before || x < reach || (!cell.equal?(before[x]) && cell != before[x]))

          pen.draw(x, y, cell)
          reach = [reach, x + spread(cell.char)].max
        end
      end
    end

    # The columns a cluster takes on a terminal that draws its characters apart.
    def spread(char)
      char.length == 1 ? 0 : char.each_char.sum { |part| Width.of_char(part) }
    end

    # Every character is one column, so the clip is worked out only once.
    def write_narrow(x, y, text, style)
      return unless y >= @clip.y && y < @clip.y + @clip.height

      first = [x, @clip.x].max
      last = [x + text.size, @clip.x + @clip.width].min
      return unless first < last

      row = @rows[y]
      cells = CELLS.for(style)
      text[first - x, last - first].each_char.with_index(first) do |char, column|
        if row[column].equal?(BLANK) && row[column + 1]&.char != ""
          row[column] = cells[char] || CELLS.add(cells, char, style)
        else
          put(column, y, char, style)
        end
      end
    end

    def write_clusters(x, y, text, style)
      cells = CELLS.for(style)
      Width.clusters(text) do |cluster|
        size = Width.of_cluster(cluster)
        next if size.zero?

        if blank?(x, y, size)
          row = @rows[y]
          row[x] = cells[cluster] || CELLS.add(cells, cluster, style)
          row[x + 1] = cells[""] || CELLS.add(cells, +"", style) if size == 2
        else
          place(x, y, cluster, size, style)
        end
        x += size
      end
    end

    # Whether a cluster can go straight in: inside the clip, with nothing to repair.
    def blank?(x, y, size)
      return false unless y >= @clip.y && y < @clip.y + @clip.height
      return false unless x >= @clip.x && x + size <= @clip.x + @clip.width

      row = @rows[y]
      row[x].equal?(BLANK) && (size == 1 || row[x + 1].equal?(BLANK)) && row[x + size]&.char != ""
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

    def restored((from, rows), area, y) = rows[y - from.y][area.x - from.x, area.width]

    # The half left outside of a wide character cut at either edge becomes a space.
    def blank_cut_edges(row, left, right)
      row[left - 1] = row[left - 1].with(char: " ") if row[left].char.empty?
      row[right] = row[right].with(char: " ") if right < width && row[right].char.empty?
    end

    def blank_partner(row, x, continuation:)
      row[x - 1] = row[x - 1].with(char: " ") if !continuation && row[x].char.empty?
      row[x + 1] = row[x + 1].with(char: " ") if x + 1 < width && row[x + 1].char.empty?
    end
  end
end
