# frozen_string_literal: true

require "test_helper"

class CanvasTest < Test::Unit::TestCase
  Canvas = Kudamono::Canvas
  Rect = Kudamono::Rect

  def canvas(width = 6, height = 2) = Canvas.new(width, height)

  test "writes text and prints plain rows without trailing spaces" do
    c = canvas
    c.write(1, 0, "hi")
    assert_equal " hi\n", c.to_s
  end

  test "ignores what falls outside" do
    c = canvas
    c.write(-2, 0, "abcdefghij")
    c.write(0, 5, "no")
    c.write(0, -1, "no")
    assert_equal "cdefgh\n", c.to_s
    assert_equal "", Canvas.new(0, 0).to_s
  end

  # Far too high for its rows to be allocated.
  test "a canvas that doesn't draw keeps marks, however high it is" do
    c = Canvas.new(6, 10**12, marking: true, drawing: false)
    all = Rect.new(0, 0, 6, 10**12)
    c.clip(all) { c.mark(:all, all) }
    c.mark(:row, Rect.new(0, 10**11, 6, 1))
    under = c.snapshot(all)
    c.write(0, 10**11, "text")
    c.clear(all, under)
    assert_equal :row, c.at(0, 10**11)
    assert_equal all, c.area_of(:all)
    assert_false c.shows?(all)
    assert_equal "", c.to_s
  end

  test "never draws half of a wide character" do
    c = canvas(4, 1)
    c.write(3, 0, "世")
    assert_equal "", c.to_s
    c.write(-1, 0, "世a")
    assert_equal " a", c.to_s
  end

  test "overwriting half of a wide character blanks the other half" do
    c = canvas(4, 1)
    c.write(0, 0, "世界")
    c.write(1, 0, "x")
    c.write(2, 0, "y")
    assert_equal " xy", c.to_s
  end

  test "control characters and newlines never reach cells" do
    c = canvas
    c.write(0, 0, "a\e\nb")
    assert_equal "a b\n", c.to_s
  end

  test "clips nest by intersection" do
    c = canvas(6, 3)
    c.clip(Rect.new(1, 0, 3, 2)) do
      c.clip(Rect.new(2, 1, 9, 9)) { 3.times { |y| c.write(0, y, "abcdef") } }
    end
    c.write(0, 2, "z")
    assert_equal "\n  cd\nz", c.to_s
  end

  test "rects never intersect to a negative size" do
    assert_equal 0, Rect.new(0, 0, 2, 2).intersect(Rect.new(5, 5, 1, 1)).width
  end

  test "a wide character written over the start of another leaves no orphan" do
    c = canvas(5, 1)
    c.write(2, 0, "世")
    c.write(1, 0, "界")
    c.write(4, 0, "x")
    assert_equal " 界 x", c.to_s
  end

  test "first diff paints everything" do
    c = canvas(3, 2)
    c.write(0, 0, "ab", Kudamono::Style.new(fg: :red))
    assert_equal "\e[0m\e[2J\e[1;1H\e[0;31mab\e[0m \e[2;1H   \e[0m", c.diff(nil)
    assert_equal c.diff(nil), c.diff(canvas(4, 2))
  end

  test "identical canvases produce no output" do
    a = canvas
    b = canvas
    [a, b].each { |c| c.write(0, 0, "世 hi") }
    assert_equal "", b.diff(a)
  end

  test "diff only repaints changed cells" do
    before = canvas
    before.write(0, 0, "abc")
    after = canvas
    after.write(0, 0, "aXc")
    after.write(4, 1, "世")
    assert_equal "\e[1;2H\e[0mX\e[2;5H世\e[0m", after.diff(before)
  end

  test "diff repaints style changes and replaced wide characters" do
    before = canvas(4, 1)
    before.write(0, 0, "世a")
    after = canvas(4, 1)
    after.write(0, 0, "xya", Kudamono::Style.new(bold: true))
    assert_equal "\e[1;1H\e[0;1mxya\e[0m", after.diff(before)
  end

  test "background shows through text that sets none" do
    c = canvas(2, 1)
    c.write(0, 0, "  ", Kudamono::Style.new(bg: :blue))
    c.write(0, 0, "a")
    assert_includes c.diff(nil), "\e[0;44ma "
  end

  test "ascii over either half of a wide character blanks the other" do
    left = canvas(4, 1)
    left.write(1, 0, "世")
    left.write(1, 0, "a")
    assert_equal " a", left.to_s
    right = canvas(4, 1)
    right.write(1, 0, "世")
    right.write(2, 0, "a")
    assert_equal "  a", right.to_s
    assert_equal "\e[0m\e[2J\e[1;1H\e[0m  a \e[0m", right.diff(nil)
  end

  test "ascii keeps the painted background unless it sets one" do
    c = canvas(3, 1)
    c.write(0, 0, "   ", Kudamono::Style.new(bg: :blue))
    c.write(0, 0, "a", Kudamono::Style.new(fg: :red))
    c.write(1, 0, "b", Kudamono::Style.new(bg: :green))
    c.write(1, 0, "c")
    assert_equal "\e[0m\e[2J\e[1;1H\e[0;31;44ma\e[0;42mc\e[0;44m \e[0m", c.diff(nil)
  end

  test "ascii is cut at every clip edge" do
    c = canvas(5, 3)
    c.clip(Rect.new(1, 1, 3, 1)) { 3.times { |y| c.write(0, y, "abcde") } }
    assert_equal "\n bcd\n", c.to_s
  end

  test "ascii starting past the right edge or wholly left of it is ignored" do
    c = canvas(3, 1)
    c.write(3, 0, "ab")
    c.write(-5, 0, "ab")
    c.clip(Rect.new(1, 0, 0, 1)) { c.write(0, 0, "abc") }
    assert_equal "", c.to_s
  end

  test "more styles than any cache holds are all drawn right" do
    styles = (0...600).map { |i| Kudamono::Style.new(fg: format("#%06x", i)) }
    c = canvas(600, 1)
    2.times { styles.each_with_index { |style, x| c.write(x, 0, "a", style) } }
    expected = styles.map { |style| "#{style}a" }.join
    assert_equal "\e[0m\e[2J\e[1;1H#{expected}\e[0m", c.diff(nil)
  end

  # What a first paint sends for a single row.
  def painted(text) = "\e[0m\e[2J\e[1;1H#{text}\e[0m"

  test "narrow text over either half of a wide character blanks the other" do
    left = canvas(4, 1)
    left.write(1, 0, "世")
    left.write(1, 0, "é")
    assert_equal painted("\e[0m é  "), left.diff(nil)
    right = canvas(4, 1)
    right.write(1, 0, "世")
    right.write(2, 0, "é")
    assert_equal painted("\e[0m  é "), right.diff(nil)
  end

  test "narrow text keeps the painted background unless it sets one" do
    c = canvas(3, 1)
    c.write(0, 0, "   ", Kudamono::Style.new(bg: :blue))
    c.write(0, 0, "é", Kudamono::Style.new(fg: :red))
    c.write(1, 0, "б", Kudamono::Style.new(bg: :green))
    c.write(1, 0, "─")
    assert_equal painted("\e[0;31;44mé\e[0;42m─\e[0;44m "), c.diff(nil)
  end

  test "narrow text is cut at every clip edge" do
    c = canvas(5, 3)
    c.clip(Rect.new(1, 1, 3, 1)) { 3.times { |y| c.write(0, y, "áβгдé") } }
    assert_equal "\n βгд\n", c.to_s
    c.write(-2, 0, "áβгдéжз")
    c.write(5, 2, "é")
    assert_equal "гдéжз\n βгд\n", c.to_s
  end

  test "wide text over blanks fills two cells each" do
    c = canvas(6, 1)
    c.write(1, 0, "世🍎")
    assert_equal painted("\e[0m 世\e[1;4H🍎\e[1;6H "), c.diff(nil)
  end

  test "wide text over narrow text replaces both columns" do
    c = canvas(5, 1)
    c.write(0, 0, "abcde")
    c.write(1, 0, "世")
    assert_equal "a世de", c.to_s
  end

  test "wide text just before a wide character, or across two, leaves no orphan" do
    before = canvas(5, 1)
    before.write(2, 0, "界")
    before.write(0, 0, "世")
    assert_equal "世界", before.to_s
    across = canvas(6, 1)
    across.write(0, 0, "世界")
    across.write(1, 0, "語")
    assert_equal " 語", across.to_s
    assert_equal painted("\e[0m 語\e[1;4H   "), across.diff(nil)
  end

  test "wide text keeps the painted background" do
    c = canvas(4, 1)
    c.write(0, 0, "    ", Kudamono::Style.new(bg: :blue))
    c.write(1, 0, "世", Kudamono::Style.new(fg: :red))
    assert_equal painted("\e[0;44m \e[0;31;44m世\e[1;4H\e[0;44m "), c.diff(nil)
  end

  test "wide text is cut at every clip edge" do
    c = canvas(6, 3)
    c.clip(Rect.new(1, 1, 4, 1)) { 3.times { |y| c.write(0, y, "世界語") } }
    assert_equal "\n  界\n", c.to_s
    assert_equal "\e[0m\e[2J\e[1;1H\e[0m      \e[2;1H  界\e[2;5H  \e[3;1H      \e[0m", c.diff(nil)
  end

  test "combining and joined sequences stay in their cells" do
    family = "👨\u200D👩\u200D👧"
    c = canvas(5, 1)
    c.write(0, 0, "e\u0301#{family}a\u200Bb")
    assert_equal "e\u0301#{family}ab", c.to_s
    assert_equal painted("\e[0me\u0301  \e[1;2H#{family}\e[1;4Hab"), c.diff(nil)
  end

  test "more distinct characters than any cache holds are all drawn right" do
    wide = (0x4E00...0x9E00).map { |code| code.chr(Encoding::UTF_8) }
    narrow = (0x400...0x480).map { |code| code.chr(Encoding::UTF_8) }.grep_v(/\p{Mn}|\p{Me}/)
    2.times do
      wide.each_slice(5000) do |slice|
        c = canvas(slice.size * 2, 1)
        c.write(0, 0, slice.join)
        assert_equal slice.join, c.to_s
      end
      c = canvas(narrow.size, 1)
      c.write(0, 0, narrow.join)
      assert_equal narrow.join, c.to_s
    end
  end

  test "clear blanks the rect, backgrounds included" do
    c = canvas(4, 2)
    2.times { |y| c.write(0, y, "abcd", Kudamono::Style.new(bg: :red)) }
    c.clear(Rect.new(1, 0, 2, 1))
    assert_equal "a  d\nabcd", c.to_s
    assert_include c.diff(nil), "a\e[0m  \e[0;41md"
  end

  test "clear turns the outer half of a cut wide character into a space of the same style" do
    c = canvas(6, 1)
    red = Kudamono::Style.new(bg: :red)
    c.write(0, 0, "日本語", red)
    c.clear(Rect.new(1, 0, 4, 1))
    assert_equal "", c.to_s
    assert_include c.diff(nil), "\e[0;41m \e[0m    \e[0;41m "
  end

  test "clear stays inside the clip, and repairs what the clip cuts" do
    c = canvas(6, 2)
    c.write(0, 0, "日本語")
    c.write(0, 1, "abcdef")
    c.clip(Rect.new(3, 0, 2, 1)) { c.clear(Rect.new(0, 0, 9, 9)) }
    assert_equal "日\nabcdef", c.to_s
  end

  test "clearing an empty or fully clipped rect does nothing" do
    c = canvas(4, 1)
    c.write(0, 0, "日本")
    [Rect.new(1, 0, 0, 1), Rect.new(1, 0, 1, 0), Rect.new(9, 9, 2, 2), Rect.new(-5, 0, 2, 1)].each { |r| c.clear(r) }
    c.clip(Rect.new(0, 0, 0, 0)) { c.clear(Rect.new(0, 0, 4, 1)) }
    assert_equal "日本", c.to_s
    assert_nothing_raised { Kudamono::Canvas.new(0, 0).clear(Rect.new(0, 0, 3, 3)) }
  end

  test "a colour string changed in place is redrawn" do
    colour = +"#ff0000"
    before = canvas(1, 1)
    before.write(0, 0, "x", Kudamono::Style.new(fg: colour))
    colour.replace("#00ff00")
    after = canvas(1, 1)
    after.write(0, 0, "x", Kudamono::Style.new(fg: colour))
    assert_equal "\e[1;1H\e[0;38;2;0;255;0mx\e[0m", after.diff(before)
    assert_false colour.frozen?
  end

  test "a wide cluster of several code points is drawn over two spaces" do
    ["\u263A\uFE0F", "1\uFE0F\u20E3"].each do |cluster|
      c = canvas(3, 1)
      c.write(1, 0, cluster)
      assert_equal painted("\e[0m   \e[1;2H#{cluster}"), c.diff(nil), cluster.dump
    end
  end

  test "a cluster that may be drawn wider redraws the cells it would write over" do
    family = "👨\u200D👩\u200D👧"
    { family => 6, "👍\u{1F3FD}" => 4 }.each do |cluster, reach|
      before = canvas(9, 2)
      2.times { |y| before.write(0, y, "  abcdefg") }
      after = canvas(9, 2)
      2.times { |y| after.write(0, y, "  abcdefg") }
      after.write(0, 0, cluster)
      redrawn = "abcdefg"[0, reach - 2]
      assert_equal "\e[1;1H\e[0m  \e[1;1H#{cluster}\e[1;3H#{redrawn}\e[0m", after.diff(before), cluster.dump
    end
  end

  test "a redrawn cluster extends what is redrawn" do
    thumb = "👍\u{1F3FD}"
    before = canvas(9, 1)
    before.write(2, 0, "#{thumb}abcde")
    after = canvas(9, 1)
    after.write(0, 0, "#{thumb}#{thumb}abcde")
    before_text = after.diff(before)
    assert_include before_text, "ab"
    assert_not_include before_text, "c"
  end

  test "a character that may be drawn one column wide is drawn over two spaces" do
    ["\u2615", "\u2B50", "\u{1F1E7}", "\u2630", "\u268F", "\u4DC0", "\u{1F6D8}", "\u{1FAE9}", "\u{1F979}"].each do |char|
      c = canvas(3, 1)
      c.write(1, 0, char)
      assert_equal painted("\e[0m   \e[1;2H#{char}"), c.diff(nil), char.dump
    end
  end

  test "ordinary wide characters are drawn once" do
    ["\u4E16", "\uD55C", "\u30AB", "\uFF21", "\u{20000}", "\u{1F34E}"].each do |char|
      c = canvas(2, 1)
      c.write(0, 0, char)
      assert_equal painted("\e[0m#{char}"), c.diff(nil), char.dump
    end
  end

  test "at is the last thing marked over a cell, clipped as drawn" do
    canvas = Kudamono::Canvas.new(10, 3, marking: true)
    canvas.mark(:under, Kudamono::Rect.new(0, 0, 10, 3))
    canvas.clip(Kudamono::Rect.new(0, 0, 4, 2)) { canvas.mark(:over, Kudamono::Rect.new(2, 1, 6, 2)) }
    assert_equal %i[over over under under], [[2, 1], [3, 1], [4, 1], [2, 2]].map { |x, y| canvas.at(x, y) }
  end

  test "at is nil where nothing is marked, and on a canvas that doesn't mark" do
    canvas = Kudamono::Canvas.new(10, 3, marking: true)
    canvas.clip(Kudamono::Rect.new(0, 0, 2, 2)) { canvas.mark(:off, Kudamono::Rect.new(5, 0, 1, 1)) }
    assert_nil canvas.at(5, 0)
    plain = Kudamono::Canvas.new(10, 3)
    plain.mark(:node, Kudamono::Rect.new(0, 0, 10, 3))
    assert_nil plain.at(0, 0)
  end

  test "a marking canvas knows where a node was drawn, clipped or not" do
    canvas = Kudamono::Canvas.new(10, 3, marking: true)
    node = Object.new
    rect = Kudamono::Rect.new(2, -1, 20, 3)
    canvas.mark(node, rect)
    assert_equal rect, canvas.rect_of(node)
    assert_nil canvas.rect_of(Object.new)
    assert_nil Kudamono::Canvas.new(1, 1).rect_of(node)
  end
end

class CanvasLinesTest < Test::Unit::TestCase
  def canvas(rows = 1, width: 8)
    Kudamono::Canvas.new(width, rows).tap { |c| yield c if block_given? }
  end

  def style(**looks) = Kudamono::Style.new(**looks)

  test "each row is printed on its own, without trailing spaces" do
    lines = canvas(3) { |c| c.write(1, 0, "a b  ") }.printed
    assert_equal ["\r\e[0m a b\e[0m", "", ""], lines
  end

  test "looks and links are closed in every row, and colours reduced" do
    painted = canvas(2) do |c|
      c.write(0, 0, "a", style(fg: "#ff0000", link: "http://x"))
      c.write(0, 1, "b", style(bold: true))
    end
    assert_equal ["\r\e]8;;http://x\e\\\e[0;38;5;196ma\e]8;;\e\\\e[0m", "\r\e[0;1mb\e[0m"],
                 painted.printed(colours: 256)
  end

  test "spaces that show are kept" do
    lines = canvas { |c| c.write(0, 0, "a  ", style(bg: :red)) }.printed
    assert_equal ["\r\e[0;41ma  \e[0m"], lines
  end

  test "after a wide character the column is named again" do
    lines = canvas { |c| c.write(0, 0, "日x") }.printed
    assert_equal ["\r\e[0m日\r\e[2Cx\e[0m"], lines
  end

  test "text_rows keeps empty rows" do
    assert_equal ["", "a", ""], canvas(3) { |c| c.write(0, 1, "a ") }.text_rows
  end
end

class CanvasCursorTest < Test::Unit::TestCase
  PLAIN = Kudamono::Style.new
  REVERSE = Kudamono::Style.new(reverse: true)

  def canvas(width = 4, height = 2) = Kudamono::Canvas.new(width, height)

  def noted(canvas, x = 1, y = 0, char = "a") = canvas.write_cursor(x, y, char, REVERSE)

  def place(canvas) = canvas.cursor && [canvas.cursor.x, canvas.cursor.y, canvas.cursor.style]

  test "a canvas has no cursor until one is written" do
    screen = canvas
    assert_nil screen.cursor
    noted(screen)
    assert_equal [1, 0, PLAIN], place(screen)
    assert_equal REVERSE, screen.style_at(1, 0)
  end

  test "a cursor outside of the clip or the canvas is not noted" do
    screen = canvas
    screen.clip(Kudamono::Rect.new(0, 0, 1, 1)) { noted(screen) }
    noted(screen, 4, 0)
    noted(screen, 0, -1)
    noted(screen, 0, 2)
    assert_nil screen.cursor
  end

  test "a cursor cut in half by the clip still writes what is seen" do
    screen = canvas
    screen.clip(Kudamono::Rect.new(2, 0, 2, 1)) { noted(screen, 1, 0, "あ") }
    assert_nil screen.cursor
    assert_equal REVERSE, screen.style_at(2, 0)
  end

  test "what is drawn or cleared over the cursor later drops it" do
    covers = {
      "write" => ->(c) { c.write(1, 0, "a", REVERSE) },
      "clear" => ->(c) { c.clear(Kudamono::Rect.new(1, 0, 1, 1)) },
      "half of a wide character" => ->(c) { c.write(0, 0, "あ") }
    }
    covers.each do |name, cover|
      screen = canvas
      noted(screen)
      cover.call(screen)
      assert_nil screen.cursor, name
    end
    screen = canvas
    noted(screen)
    screen.write(2, 0, "z")
    assert_not_nil screen.cursor
  end

  test "without the cursor the cell has the style it had before" do
    screen = canvas
    screen.write(0, 0, "    ", Kudamono::Style.new(bg: :blue, dim: true))
    noted(screen)
    bare = screen.without_cursor
    assert_equal Kudamono::Style.new(bg: :blue, dim: true), bare.style_at(1, 0)
    assert_equal screen.to_s, bare.to_s
    assert_equal Kudamono::Style.new(bg: :blue, reverse: true), screen.style_at(1, 0)
  end

  test "without a cursor the canvas is itself" do
    screen = canvas
    assert_same screen, screen.without_cursor
  end
end
