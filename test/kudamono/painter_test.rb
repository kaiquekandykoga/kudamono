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
