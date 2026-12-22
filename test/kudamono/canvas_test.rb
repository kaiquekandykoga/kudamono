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
end
