# frozen_string_literal: true

require "widget_helper"

class OverlayTest < WidgetTestCase
  def overlay(*layers, **options) = tree(W::Overlay.new(**options), *layers)

  def base(**options) = label((["." * 7] * 5).join("\n"), **options)

  test "layers are painted in order, the first filling the inside and the next at its natural size" do
    node = overlay(base, label("ab"))
    assert_equal [".......", ".......", "..ab...", ".......", "......."], lines(node, 7, 5)
  end

  test "layers above the first are opaque, while the first keeps the overlay's background" do
    node = overlay(base, label("", width: 3, height: 1), bg: :blue)
    assert_equal [".......", ".......", "..   ..", ".......", "......."], lines(node, 7, 5)
    tinted = overlay(label("", bg: :red), label("x", width: 3))
    assert_include paint(tinted, 5, 1).diff(nil), "\e[0;41m \e[0mx  \e[0;41m "
    plain = overlay(label("a"), bg: :blue)
    assert_include paint(plain, 2, 1).diff(nil), "\e[0;44ma "
  end

  test "wide characters cut by the edges of a layer become spaces" do
    node = overlay(label("日本語日本", wrap: false), label("x", width: 4))
    assert_equal ["日 x    本"], lines(node, 10, 1)
  end

  # Shows how much room it was given.
  def hashes(**options) = label((["#" * 9] * 9).join("\n"), wrap: false, **options)

  test "a layer is as large as its own size, or the inside if it grows, never more" do
    assert_equal ["", " ##", ""], lines(overlay(label(""), hashes(width: 2, height: 1)), 4, 3)
    assert_equal ["####"] * 3, lines(overlay(label(""), label("#", grow: 1, bg: :red), hashes(grow: 1)), 4, 3)
    assert_equal ["####"] * 3, lines(overlay(label(""), hashes(width: 20, height: 20)), 4, 3)
    assert_equal ["", " ##", ""], lines(overlay(hashes(width: 2, height: 1)), 4, 3)
    assert_equal ["", " ###", " ###", " ###", ""], lines(overlay(label(""), hashes(grow: 1), padding: 1), 5, 5)
  end

  test "a layer's height is measured with its real width" do
    assert_equal ["", " aaa", " bbb", ""], lines(overlay(label(""), label("aaa bbb", width: 3)), 6, 4)
    assert_equal ["aaaa", "bbbb"], lines(overlay(label(""), label("aaaa bbbb")), 4, 2)
  end

  test "align and valign place every layer, rounding down" do
    at = lambda do |**options|
      lines(overlay(label("ab", width: 2, height: 1), label("x"), **options), 6, 4)
    end
    assert_equal ["xb", "", "", ""], at.call(align: :left, valign: :top)
    assert_equal ["    ax", "", "", ""], at.call(align: :right, valign: :top)
    assert_equal ["", "", "", "    ab"], lines(overlay(label("ab", width: 2, height: 1), align: :right, valign: :bottom), 6, 4)
    assert_equal ["", "  x", "", ""], lines(overlay(label(""), label("x")), 6, 4)
    assert_equal ["", "", "", "     x"], lines(overlay(label(""), label("x"), align: :right, valign: :bottom), 6, 4)
  end

  test "unknown alignments raise" do
    assert_raise_message("unknown align :up") { W::Overlay.new(align: :up) }
    assert_raise_message("unknown valign :up") { W::Overlay.new(valign: :up) }
  end

  test "the natural size is that of the largest layer in each direction, plus the frame" do
    node = overlay(label("abcdef"), label("a\nb\nc"), border: :single, padding: 1)
    assert_equal [10, 7], [node.natural_width(40), node.natural_height(10)]
    wrapping = overlay(label("x"), label("aaaa bbbb", width: 4))
    assert_equal 2, wrapping.natural_height(10)
    assert_equal [0, 0], [overlay.natural_width(9), overlay.natural_height(9)]
  end

  test "no layers, and tiny or zero sizes, never crash" do
    [[0, 0], [1, 1], [2, 0], [0, 2], [3, 3]].each do |width, height|
      assert_nothing_raised do
        paint(overlay, width, height)
        paint(overlay(label("日本"), label("日"), border: :single, padding: 2), width, height)
      end
    end
  end

  test "a layer that grows without end fills the inside" do
    assert_equal ["####"] * 3, lines(overlay(label(""), hashes(grow: Float::INFINITY)), 4, 3)
  end

  test "align: nil means the default" do
    node = overlay(label(""), label("x"), align: nil)
    assert_equal ["", "  x", ""], lines(node, 5, 3)
  end

  test "valign: nil means the default" do
    node = overlay(label(""), label("x"), valign: nil)
    assert_equal ["", "  x", ""], lines(node, 5, 3)
  end
end
