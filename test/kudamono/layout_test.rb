# frozen_string_literal: true

require "widget_helper"

class LayoutTest < WidgetTestCase
  test "label accepts any object, wraps and aligns" do
    assert_equal ["42", ""], lines(label(42), 5, 2)
    assert_equal ["ab", "cd"], lines(label("ab cd"), 3, 2)
    assert_equal ["ab c", ""], lines(label("ab cd", wrap: false), 4, 2)
    assert_equal ["    ab"], lines(label("ab", align: :right), 6, 1)
    assert_equal ["  ab"], lines(label("ab", align: :center), 6, 1)
    assert_raise(ArgumentError) { label("x", align: :middle) }
  end

  test "unknown options raise and name the option" do
    error = assert_raise(ArgumentError) { label("x", colour: :red) }
    assert_match(/colour/, error.message)
    assert_raise(ArgumentError) { W::Vertical.new(gapp: 1) }
  end

  test "vertical stacks children with a gap" do
    vertical = tree(W::Vertical.new(gap: 1), label("a"), label("b"))
    assert_equal ["a", "", "b"], lines(vertical, 3, 3)
    assert_equal 3, vertical.natural_height(3)
    assert_equal 1, vertical.natural_width(9)
  end

  test "horizontal places children side by side" do
    horizontal = tree(W::Horizontal.new(gap: 2), label("ab"), label("c\nd"))
    assert_equal ["ab  c", "    d"], lines(horizontal, 8, 2)
    assert_equal 2, horizontal.natural_height(8)
    assert_equal 5, horizontal.natural_width(20)
  end

  test "grow shares leftover space by weight and uses all of it" do
    horizontal = tree(W::Horizontal.new, label("aaaaaa", grow: 1, wrap: false), label("bbbbbbbbbbbb", grow: 2, wrap: false))
    assert_equal ["aaabbbbbbb"], lines(horizontal, 10, 1)
  end

  test "fractional grow weights use exactly all the leftover" do
    [1, 2, 3, 7, 10, 33, 80, 101].each do |size|
      (1..99).each do |k|
        parts = [label("a" * 200, grow: k / 100.0, wrap: false), label("b" * 200, grow: 1 - (k / 100.0), wrap: false)]
        row = lines(tree(W::Horizontal.new, *parts), size, 1).first
        assert_equal size, row.length, "k=#{k} size=#{size}"
        assert_equal (size * k / 100r).floor, row.count("a"), "k=#{k} size=#{size}" if k == 30
      end
    end
  end

  test "weights that do not add up exactly in floating point lose no cell" do
    [[29, [0.01, 0.01]], [31, [0.1, 0.1, 0.1]]].each do |size, weights|
      parts = weights.map { |weight| label("a" * 200, grow: weight, wrap: false) }
      assert_equal "a" * size, lines(tree(W::Horizontal.new, *parts), size, 1).first
    end
  end

  test "a zero or negative grow weight does not grow" do
    [0.0, -1].each do |weight|
      row = tree(W::Horizontal.new, label("a", grow: weight), label("", grow: 0.5), label("z"))
      assert_equal ["a    z"], lines(row, 6, 1)
    end
  end

  test "an empty growing label pushes what follows to the end" do
    horizontal = tree(W::Horizontal.new, label("a"), label("", grow: 1), label("z"))
    assert_equal ["a    z"], lines(horizontal, 6, 1)
    vertical = tree(W::Vertical.new, label("", grow: 1), label("z"))
    assert_equal ["", "", "z"], lines(vertical, 1, 3)
  end

  test "fixed sizes win and overflow clips later children" do
    vertical = tree(W::Vertical.new, label("aaaa", width: 2, height: 2), label("b"), label("c"))
    assert_equal ["aa", "aa", "b"], lines(vertical, 4, 3)
    horizontal = tree(W::Horizontal.new, label("abcd"), label("ef"))
    assert_equal ["abc"], lines(horizontal, 3, 1)
  end

  test "a layout draws a border with a title" do
    boxed = tree(W::Vertical.new(title: "Hi"), label("x"))
    assert_equal ["┌ Hi ──┐", "│x     │", "└──────┘"], lines(boxed, 8, 3)
    assert_equal 3, boxed.natural_height(8)
    assert_equal 6, boxed.natural_width(20)
  end

  test "borders, padding and truncated titles" do
    assert_equal ["╭──╮", "╰──╯"], lines(W::Vertical.new(border: :round), 4, 2)
    assert_equal ["╔══╗", "╚══╝"], lines(W::Vertical.new(border: :double), 4, 2)
    assert_equal ["┏━━┓", "┗━━┛"], lines(W::Vertical.new(border: :thick), 4, 2)
    assert_equal ["┌ ab ┐"], lines(W::Vertical.new(title: "abcdef"), 6, 1)
    padded = tree(W::Vertical.new(border: :single, padding: 1), label("x"))
    assert_equal ["┌───┐", "│   │", "│ x │", "│   │", "└───┘"], lines(padded, 5, 5)
    error = assert_raise(ArgumentError) { W::Vertical.new(border: :dotted) }
    assert_match(/dotted/, error.message)
  end

  test "layout style colours the border and title but not the content" do
    out = paint(tree(W::Vertical.new(title: "t", fg: :red), label("x")), 6, 3).diff(nil)
    assert_include out, "\e[0;31m┌ t ─┐"
    assert_include out, "\e[0mx"
  end

  test "background fills the area of a widget" do
    out = paint(tree(W::Horizontal.new(bg: :blue), label("a")), 3, 1).diff(nil)
    assert_include out, "\e[0;44ma  "
  end

  test "padding works without a border" do
    padded = tree(W::Vertical.new(padding: 1), label("x"))
    assert_equal ["", " x", ""], lines(padded, 3, 3)
    assert_equal 3, padded.natural_height(3)
    assert_equal 3, padded.natural_width(9)
  end

  test "every layout takes a frame and clips its children to the inside" do
    horizontal = tree(W::Horizontal.new(border: :single), label("abcdef", wrap: false), label("g"))
    assert_equal ["┌───┐", "│abc│", "└───┘"], lines(horizontal, 5, 3)
    assert_equal 3, horizontal.natural_height(20)
    assert_equal 9, horizontal.natural_width(20)
  end

  test "layout background fills the border and the inside, using only bg" do
    node = tree(W::Vertical.new(border: :single, bg: :blue, underline: true), label("x"))
    out = paint(node, 4, 3).diff(nil)
    assert_include out, "\e[0;4;44m┌──┐"
    assert_include out, "\e[0;44mx "
    assert_not_include out, "\e[0;4;44mx"
  end

  test "a reversed label highlights its whole row, a reversed layout only its frame" do
    out = paint(tree(W::Vertical.new, label("ab", reverse: true)), 4, 1).diff(nil)
    assert_include out, "\e[0;7mab  "
    out = paint(tree(W::Vertical.new(reverse: true), label("x")), 3, 1).diff(nil)
    assert_not_include out, "\e[0;7m"
  end

  def scrolled(index, height, *children, **options)
    lines(tree(W::Vertical.new(scroll_to: index, **options), *children), 3, height)
  end

  def abcde = %w[a b c d e].map { |text| label(text) }

  test "scroll_to shifts the content just enough to show that child" do
    assert_equal %w[a b c], scrolled(nil, 3, *abcde)
    assert_equal %w[a b c], scrolled(2, 3, *abcde)
    assert_equal %w[b c d], scrolled(3, 3, *abcde)
    assert_equal %w[c d e], scrolled(4, 3, *abcde)
    assert_equal ["a", "b", ""], scrolled(1, 3, label("a"), label("b"))
  end

  test "scroll_to counts gaps and shows a child taller than the area from its start" do
    assert_equal ["b", "", "c"], scrolled(2, 3, *abcde, gap: 1)
    assert_equal %w[b c], scrolled(1, 2, label("a"), label("b\nc\nd"), label("e"))
  end

  test "scroll_to clamps the index and accepts no children" do
    assert_equal %w[c d e], scrolled(99, 3, *abcde)
    assert_equal %w[a b c], scrolled(-4, 3, *abcde)
    assert_equal ["", ""], scrolled(3, 2)
  end

  test "scrolled content never draws over the border or the siblings" do
    list = tree(W::Vertical.new(scroll_to: 4, border: :single, grow: 1), *abcde)
    column = tree(W::Vertical.new, label("top"), list, label("end"))
    assert_equal ["top", "┌─┐", "│d│", "│e│", "└─┘", "end"], lines(column, 3, 6)
    assert_raise(ArgumentError) { W::Horizontal.new(scroll_to: 1) }
  end

  test "tiny sizes never crash" do
    node = tree(W::Vertical.new(gap: 1),
                tree(W::Vertical.new(title: "世界", padding: 1), label("世界", grow: 1)),
                tree(W::Horizontal.new(gap: 3), label("ab"), label("", grow: 1)))
    [[0, 0], [1, 1], [1, 0], [0, 1], [2, 2], [3, 9]].each do |width, height|
      assert_nothing_raised { paint(node, width, height) }
      assert_nothing_raised { node.natural_height(width) + node.natural_width(width) }
    end
  end

  test "vertical measures a child wider than itself at the width it is drawn at" do
    vertical = tree(W::Vertical.new, label("one two three four", width: 50), label("END"))
    assert_equal ["one two", "three four", "END"], lines(vertical, 12, 3)
    assert_equal 3, vertical.natural_height(12)
  end

  test "horizontal limits each child to the room left" do
    row = tree(W::Horizontal.new, label("> > "), label("one two three four"))
    assert_equal ["> > one two", "    three", "    four"], lines(row, 12, 3)
    assert_equal 3, row.natural_height(12)
    right = tree(W::Horizontal.new, label("hi", width: 50, align: :right))
    assert_equal ["          hi"], lines(right, 12, 1)
    full = tree(W::Horizontal.new(gap: 2), label("abcd", width: 4), label("efgh"), label("ij"))
    assert_equal ["abcd"], lines(full, 4, 1)
  end

  test "negative sizes count as none" do
    row = tree(W::Horizontal.new, label("gone", width: -3), label("abcdef"))
    assert_equal ["abcdef"], lines(row, 12, 1)
    column = tree(W::Vertical.new, label("gone", height: -1), label("abc"), label("z", grow: 1))
    assert_equal %w[abc z], lines(column, 3, 2)
    assert_equal [0, 0], [label("x", width: -2).natural_width(9), label("x", height: -2).natural_height(9)]
  end

  test "an empty title leaves the border unbroken and the width alone" do
    ["", "\e[1m\a"].each do |title|
      box = tree(W::Vertical.new(title: title), label("x"))
      assert_equal ["┌────┐", "│x   │", "└────┘"], lines(box, 6, 3), title.dump
      assert_equal 3, box.natural_width(20), title.dump
    end
  end

  test "a horizontal is naturally wide enough for what its growing children share" do
    dialog = lambda do |*weights, **options|
      children = weights.zip(%w[abcdef x]).map { |weight, text| label(text, grow: weight) }
      tree(W::Horizontal.new(**options), *children, label("No"))
    end
    assert_equal 14, dialog.call(1, 1).natural_width(30)
    assert_equal 16, dialog.call(1, 1, gap: 1).natural_width(30)
    assert_equal 10, dialog.call(3, 1).natural_width(30)
    assert_equal 10, dialog.call(0.3, 0.1).natural_width(30)
    assert_equal 12, dialog.call(1, 1).natural_width(12)
    assert_equal 8, dialog.call(1, 1).natural_width(5)
  end

  test "a growing child with its own width shares nothing" do
    horizontal = tree(W::Horizontal.new, label("abcdef", grow: 1), label("x", grow: 1, width: 3))
    assert_equal 9, horizontal.natural_width(30)
  end

  test "a vertical limits its children to the room left, so a nested one scrolls" do
    inner = tree(W::Vertical.new(scroll_to: 9), *(0..9).map { |i| label("i#{i}") })
    outer = tree(W::Vertical.new, label("top"), inner)
    assert_equal %w[top i8 i9], lines(outer, 3, 3)
  end

  test "a box taller than the room left keeps its bottom border" do
    box = tree(W::Vertical.new(border: :single, scroll_to: 9), *(0..9).map { |i| label("i#{i}") })
    assert_equal ["┌──┐", "│i8│", "│i9│", "└──┘"], lines(tree(W::Vertical.new, box), 4, 4)
  end

  test "grow: nil means no growing" do
    assert_equal 0, label("a", grow: nil).grow
    assert_equal ["ab"], lines(tree(W::Horizontal.new, label("a", grow: nil), label("b")), 2, 1)
  end

  test "fractional sizes are rounded down to whole cells" do
    node = label("x", width: 3.7, height: 2.5)
    assert_equal [3, 2], [node.width, node.height]
    assert_equal [0, 0], [label("x", width: -0.5).width, label("x", height: 0.9).height]
    box = tree(W::Vertical.new(width: 4.8, height: 3.5, border: :single), label("x"))
    assert_equal ["┌──┐", "│x │", "└──┘", ""], lines(tree(W::Vertical.new, box), 6, 4).map(&:rstrip)
  end

  test "an endless size still means all of the cell" do
    assert_equal ["ab"], lines(tree(W::Vertical.new, label("ab", width: Float::INFINITY)), 2, 1)
  end
end
