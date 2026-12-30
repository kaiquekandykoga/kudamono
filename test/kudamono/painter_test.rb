# frozen_string_literal: true

require "test_helper"
require "screen_emulator"

class PainterTest < Test::Unit::TestCase
  SYNC = "\e[?2026h"
  DONE = "\e[?2026l"

  def canvas(text, width: 4, height: 1, **style)
    Kudamono::Canvas.new(width, height).tap { |c| c.write(0, 0, text, Kudamono::Style.new(**style)) }
  end

  def screen(width = 4, height = 1) = Kudamono::Rect.new(0, 0, width, height)

  def painter(inline: false, colours: :full) = Kudamono::Painter.new(inline: inline, colours: colours)

  test "each paint is synchronized, with the mode before the first one only" do
    paint = painter
    assert_equal "MODE#{SYNC}#{canvas("a").diff(nil)}#{DONE}", paint.paint(canvas("a"), screen, "MODE")
    assert_equal "#{SYNC}#{canvas("b").diff(canvas("a"))}#{DONE}", paint.paint(canvas("b"), screen, "MODE")
  end

  test "an unchanged canvas writes nothing" do
    paint = painter
    paint.paint(canvas("a"), screen, "MODE")
    assert_equal "", paint.paint(canvas("a"), screen, "MODE")
  end

  test "after forget everything is painted again, mode and all" do
    paint = painter
    first = paint.paint(canvas("a"), screen, "MODE")
    assert_true paint.painted?
    paint.forget
    assert_false paint.painted?
    assert_equal first, paint.paint(canvas("a"), screen, "MODE")
  end

  test "colours are reduced to what the terminal shows" do
    out = painter(colours: 256).paint(canvas("a", fg: "#ff0000"), screen, "")
    assert_include out, "\e[0;38;5;196ma"
    out = painter(colours: :none).paint(canvas("a", fg: :red, bold: true), screen, "")
    assert_include out, "\e[0;1ma"
  end
end

class CursorPainterTest < Test::Unit::TestCase
  SYNC = "\e[?2026h"
  DONE = "\e[?2026l"
  SHOW = "\e[?25h"
  HIDE = "\e[?25l"
  SCREEN = Kudamono::Rect.new(0, 0, 4, 2)

  def setup
    @painter = Kudamono::Painter.new(inline: false, colours: :full)
  end

  def canvas(text, cursor: nil)
    Kudamono::Canvas.new(4, 2).tap do |screen|
      screen.write(0, 0, text)
      next unless cursor

      char = text[cursor[0]] || " "
      screen.write_cursor(*cursor, cursor[1].zero? ? char : " ", Kudamono::Style.new(reverse: true))
    end
  end

  def paint(screen) = @painter.paint(screen, SCREEN, "MODE")

  test "the cursor is shown after the cells, whose own is not painted" do
    out = paint(canvas("ab", cursor: [1, 0]))
    assert_equal "MODE#{SYNC}#{canvas("ab").diff(nil)}\e[1;2H#{SHOW}#{DONE}", out
  end

  test "it is hidden while cells are painted and shown again" do
    paint(canvas("a", cursor: [1, 0]))
    out = paint(canvas("ab", cursor: [2, 0]))
    assert_equal "#{SYNC}#{HIDE}#{canvas("ab").diff(canvas("a"))}\e[1;3H#{SHOW}#{DONE}", out
  end

  test "a cursor that only moved is only moved" do
    paint(canvas("ab", cursor: [2, 0]))
    assert_equal "#{SYNC}\e[1;1H#{DONE}", paint(canvas("ab", cursor: [0, 0]))
    assert_equal "#{SYNC}\e[2;4H#{DONE}", paint(canvas("ab", cursor: [3, 1]))
  end

  test "nothing is written when neither the cells nor the cursor changed" do
    paint(canvas("ab", cursor: [1, 0]))
    assert_equal "", paint(canvas("ab", cursor: [1, 0]))
  end

  test "it appears and goes away without any cell changing" do
    paint(canvas("ab"))
    assert_equal "#{SYNC}\e[1;2H#{SHOW}#{DONE}", paint(canvas("ab", cursor: [1, 0]))
    assert_equal "#{SYNC}#{HIDE}#{DONE}", paint(canvas("ab"))
    assert_equal "", paint(canvas("ab"))
  end

  test "it is hidden when it goes away as cells change" do
    paint(canvas("ab", cursor: [1, 0]))
    assert_equal "#{SYNC}#{HIDE}#{canvas("c").diff(canvas("ab"))}#{DONE}", paint(canvas("c"))
  end

  test "after forget the mode has hidden it, so it is only shown" do
    first = paint(canvas("ab", cursor: [1, 0]))
    @painter.forget
    assert_equal first, paint(canvas("ab", cursor: [1, 0]))
  end

  test "an inline paint leaves the cursor drawn in its cell" do
    painter = Kudamono::Painter.new(inline: true, colours: :full)
    out = painter.paint(canvas("ab", cursor: [1, 0]), SCREEN, "")
    assert_include out, "\e[0;7mb"
    assert_not_include out, SHOW
  end
end

class InlinePainterTest < Test::Unit::TestCase
  def setup
    @painter = Kudamono::Painter.new(inline: true, colours: :full)
    @terminal = ScreenEmulator.new(10, 6)
    @terminal.feed("one\r\ntwo\r\nthree\r\n")
    @above = %w[one two three]
  end

  def canvas(*rows)
    Kudamono::Canvas.new(10, rows.size).tap { |c| rows.each_with_index { |text, y| c.write(0, y, text) } }
  end

  def paint(canvas, screen_height: 6)
    out = @painter.paint(canvas, Kudamono::Rect.new(0, 0, 10, screen_height), "")
    @terminal.feed(out)
    out
  end

  def assert_shows(*rows)
    assert_equal (@above + canvas(*rows).to_s.split("\n", -1)).reverse.drop_while(&:empty?).reverse,
                 @terminal.history
    assert_equal 0, @terminal.column, "the cursor is parked at column 0"
    assert_equal @above.size - @terminal.scrollback.size, @terminal.row, "and on the first row"
  end

  test "a first paint keeps a line that was left unfinished" do
    ["", "C", "Choose: ", "0123456789"].each do |text|
      [["one"], %w[one two three four five six]].each do |above|
        painter = Kudamono::Painter.new(inline: true, colours: :full)
        terminal = ScreenEmulator.new(10, 6)
        terminal.feed(above.map { |line| "#{line}\r\n" }.join + text)
        2.times do
          terminal.feed(painter.paint(canvas("ab", "cd"), Kudamono::Rect.new(0, 0, 10, 6), ""))
          painter.forget
        end
        kept = text.empty? ? above : [*above, text.rstrip]
        # The second one, after `forget`, starts in column 0 and so takes no row.
        assert_equal [*kept, "ab", "cd"], terminal.history, "#{text.inspect} after #{above.size} rows"
      end
    end
  end

  test "an inline paint draws below what is there, with relative moves only" do
    out = paint(canvas("ab", "cd"))
    assert_shows "ab", "cd"
    assert_not_match(/\e\[[\d;]*H|\e\[2J/, out)
  end

  test "trailing and untouched blank cells are not written" do
    out = paint(canvas("a  b", ""))
    assert_include out, "a\r\e[3Cb"
    assert_not_include out, "a "
    assert_not_match(/b +\e/, out)
  end

  test "a changed cell is written alone when the height stays" do
    paint(canvas("abc", "def", "ghi"))
    out = paint(canvas("abc", "dXf", "ghi"))
    assert_shows "abc", "dXf", "ghi"
    assert_not_include out, "\e[J"
    assert_not_include out, "g"
  end

  test "the region grows and shrinks, also where the screen scrolls" do
    paint(canvas("a", "b"))
    assert_shows "a", "b"
    paint(canvas("0123456789", "2222222222", "3", "4", "0123456789"))
    assert_shows "0123456789", "2222222222", "3", "4", "0123456789"
    assert_equal %w[one two], @terminal.scrollback
    paint(canvas("x"))
    assert_shows "x"
    paint(canvas("x", "漢字漢字漢", "", "y", "", "z"))
    assert_shows "x", "漢字漢字漢", "", "y", "", "z"
    paint(canvas("0123456789", "0123456789", "0123456789", "0123456789", "0123456789", "0123456789"))
    paint(canvas("0123456789", "0123456789", "0123456789", "0123456789", "0123456789", "012345678X"))
    assert_shows(*(["0123456789"] * 5), "012345678X")
    paint(canvas(""))
    assert_shows ""
  end

  test "an empty canvas still clears what was shown" do
    paint(canvas("a", "b"))
    paint(canvas(""))
    assert_shows ""
  end

  test "a new terminal size paints everything" do
    paint(canvas("a"))
    assert_include paint(canvas("a"), screen_height: 8), "\e[J"
    assert_equal "", paint(canvas("a"), screen_height: 8)
  end

  test "a character that may be drawn wider cannot wrap off the region" do
    out = paint(canvas("a"))
    assert_operator out.index("\e[?7l"), :<, out.index("a")
    assert_operator out.index("\e[?7h"), :>, out.index("a")
  end
end

class SaidPainterTest < Test::Unit::TestCase
  def setup
    @painter = Kudamono::Painter.new(inline: true, colours: :full)
    @terminal = ScreenEmulator.new(10, 6)
  end

  def canvas(*rows, **style)
    Kudamono::Canvas.new(10, rows.size).tap do |c|
      rows.each_with_index { |text, y| c.write(0, y, text, Kudamono::Style.new(**style)) }
    end
  end

  def screen = Kudamono::Rect.new(0, 0, 10, 6)

  def paint(region, said = [])
    out = @painter.paint(region, screen, "", said)
    @terminal.feed(out)
    out
  end

  def said(*rows) = canvas(*rows).printed

  def assert_region(history, first_row)
    assert_equal history, @terminal.history
    assert_equal [first_row, 0], [@terminal.row, @terminal.column], "parked at the start of the region"
  end

  test "rows said go above a region at the top, in one synchronized write" do
    paint(canvas("ab", "cd"))
    out = paint(canvas("ab", "cd"), said("one", "", "two"))
    assert_region ["one", "", "two", "ab", "cd"], 3
    assert_equal 1, out.scan("\e[?2026h").size
    assert_true out.start_with?("\e[?2026h") && out.end_with?("\e[?2026l")
  end

  test "rows said scroll a region at the bottom into the scrollback" do
    @terminal.feed("1\r\n2\r\n3\r\n4\r\n5\r\n")
    paint(canvas("ab", "cd"))
    paint(canvas("ab", "cd"), said("one", "two"))
    assert_region %w[1 2 3 4 5 one two ab cd], 4
    paint(canvas("xy", "cd"))
    assert_region %w[1 2 3 4 5 one two xy cd], 4
  end

  test "more rows than the screen has all stay" do
    rows = (1..15).map(&:to_s)
    paint(canvas("ab"))
    paint(canvas("ab"), said(*rows))
    assert_region [*rows, "ab"], 5
  end

  test "the region may grow or shrink along with it" do
    paint(canvas("ab"))
    paint(canvas("ab", "cd", "ef"), said("one"))
    assert_region %w[one ab cd ef], 1
    paint(canvas("gh"), said("two"))
    assert_region %w[one two gh], 2
    paint(canvas("gh", "ij"))
    assert_region %w[one two gh ij], 2
  end

  test "before the first paint, unfinished text stays above" do
    @terminal.feed("Choose: ")
    paint(canvas("ab"), said("one"))
    assert_region ["Choose:", "one", "ab"], 2
  end

  test "after the app has quit only the rows are printed, where the region was" do
    paint(canvas("ab", "cd"))
    @terminal.feed(@painter.print_above(said("bye"), screen))
    assert_equal ["bye"], @terminal.history
    assert_equal [1, 0], [@terminal.row, @terminal.column]
  end

  test "nothing said prints nothing" do
    paint(canvas("ab"))
    assert_equal "", @painter.print_above([], screen)
  end

  test "looks are closed before what follows" do
    paint(canvas("ab"))
    out = paint(canvas("ab"), canvas("red", fg: :red, bg: :blue).printed)
    assert_include out, "\e[0;31;44mred\e[0m\r\n"
  end
end
