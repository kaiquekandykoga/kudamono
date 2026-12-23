# frozen_string_literal: true

require "app_helper"
require "widget_helper"
require "timeout"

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

  test "scroll_to counts hidden children in the index but gives them no gap" do
    list = lambda do |index|
      children = [label("a"), label("h", height: 0), label("b"), label("c"), label("g", height: 0)]
      scrolled(index, 3, *children, gap: 1)
    end
    assert_equal ["a", "", "b"], list.(2)
    assert_equal ["b", "", "c"], list.(3)
    # A hidden target: the place where it would be.
    assert_equal ["a", "", "b"], list.(1)
    assert_equal ["b", "", "c"], list.(4)
    assert_equal ["", "", ""], scrolled(1, 3, label("a", height: 0), label("b", height: 0), gap: 1)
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

  test "title: false means no title" do
    box = tree(W::Vertical.new(title: false), label("x"))
    assert_equal ["x"], lines(box, 1, 1)
  end

  test "a title with nothing to show leaves the border unbroken" do
    assert_equal ["┌───┐", "└───┘"], lines(W::Vertical.new(title: "日本"), 5, 2)
    invisible = W::Vertical.new(title: "\u200b")
    assert_equal ["┌────┐", "└────┘"], lines(invisible, 6, 2)
    assert_equal 2, invisible.natural_width(20)
  end

  test "gap: nil means no gap" do
    vertical = tree(W::Vertical.new(gap: nil), label("a"), label("b"))
    assert_equal %w[a b], lines(vertical, 1, 2)
    assert_equal 2, vertical.natural_height(1)
  end

  test "a fractional gap is rounded down" do
    vertical = tree(W::Vertical.new(gap: 1.5), label("a"), label("b"), label("c"))
    assert_equal ["a", "", "b", "", "c"], lines(vertical, 1, 5)
    assert_equal 5, vertical.natural_height(1)
  end

  test "a negative gap counts as none" do
    vertical = tree(W::Vertical.new(gap: -1), label("a"), label("b"))
    assert_equal %w[a b], lines(vertical, 1, 2)
    assert_equal 2, vertical.natural_height(1)
  end

  test "a size of false means none, beside a size of 0 too" do
    box = tree(W::Horizontal.new, label("x", width: false, height: 0), label("y"))
    assert_equal ["y"], lines(box, 4, 1).map(&:rstrip)
    box = tree(W::Vertical.new, label("x", height: false, width: 0), label("y"))
    assert_equal ["y"], lines(box, 4, 1).map(&:rstrip)
  end

  test "a minimum or maximum of false means none" do
    %i[min_width min_height max_width max_height].each do |name|
      assert_nil label("x", name => false, width: 3).public_send(name), name.to_s
    end
    %i[width height].each { |name| assert_nil label("x", name => false).public_send(name), name.to_s }
    box = tree(W::Horizontal.new, label("x", min_width: false, max_width: 10), label("y"))
    assert_equal ["xy"], lines(box, 4, 1).map(&:rstrip)
    box = tree(W::Vertical.new, label("x", min_height: false, max_height: 10), label("y"))
    assert_equal ["x", "y"], lines(box, 4, 2).map(&:rstrip)
  end

  test "padding: nil and false mean none" do
    [nil, false].each do |padding|
      vertical = tree(W::Vertical.new(padding: padding), label("x"))
      assert_equal ["x"], lines(vertical, 1, 1)
      assert_equal 1, vertical.natural_width(9)
    end
  end

  test "a fractional padding is rounded down" do
    box = tree(W::Vertical.new(padding: 1.5), label("x"))
    assert_equal ["", " x", ""], lines(box, 3, 3)
    assert_equal [3, 3], [box.natural_width(9), box.natural_height(9)]
  end

  test "a negative padding counts as none" do
    box = tree(W::Vertical.new(border: :single, padding: -1), label("x"))
    assert_equal ["┌─┐", "│x│", "└─┘"], lines(box, 3, 3)
    assert_equal [3, 3], [box.natural_width(9), box.natural_height(9)]
  end

  test "endless growing takes all the leftover, shared equally" do
    row = tree(W::Horizontal.new, label("a", grow: Float::INFINITY), label("b", grow: 5),
               label("c", grow: Float::INFINITY), label("d"))
    assert_equal ["a  c   d"], lines(row, 8, 1)
    assert_equal 4, row.natural_width(20)
    column = tree(W::Vertical.new, label("a", grow: Float::INFINITY), label("z"))
    assert_equal ["a", "", "z"], lines(column, 1, 3)
    assert_equal 2, column.natural_height(1)
  end

  # A real number that has no rationalize, as BigDecimal has none.
  class Decimal < Numeric
    def initialize(value)
      super()
      @value = value
    end

    def <=>(other) = @value <=> other
    def coerce(other) = [Decimal.new(other), self]
    def to_r = @value
  end

  test "grow takes any real number, with or without rationalize" do
    row = tree(W::Horizontal.new, label("a", grow: Decimal.new(3r)), label("b", grow: Decimal.new(1r)))
    assert_equal ["a  b"], lines(row, 4, 1)
    assert_equal 4, row.natural_width(20)
  end

  test "NaN sizes count as none" do
    nan = 0 / 0.0
    node = label("x", width: nan, height: nan)
    assert_equal [0, 0], [node.width, node.height]
    box = tree(W::Vertical.new(gap: nan, padding: nan), label("a"), label("b"))
    assert_equal %w[a b], lines(box, 1, 2)
    assert_equal ["b"], lines(tree(W::Horizontal.new, node, label("b")), 1, 1)
  end

  test "an endlessly high child of a scrolling vertical is as high as the visible area" do
    tall = label("a", height: Float::INFINITY)
    assert_equal ["a", ""], lines(tree(W::Vertical.new(scroll_to: 1), label("z"), tall), 1, 2)
    boxed = tree(W::Vertical.new(border: :single, height: Float::INFINITY), label("x"))
    node = tree(W::Vertical.new(scroll_to: 1), label("top"), boxed)
    Timeout.timeout(2) { assert_equal ["┌─┐", "│x│", "└─┘"], lines(node, 3, 3) }
  end

  test "an endless height deep inside a scrolling vertical is the visible area too" do
    [W::Vertical.new(border: :single), W::Grid.new(columns: 1, border: :single),
     W::Overlay.new(border: :single)].each do |layout|
      nested = tree(layout, label("x", height: Float::INFINITY))
      node = tree(W::Vertical.new(scroll_to: 1), label("top"), nested)
      Timeout.timeout(2) { assert_equal ["┌─┐", "│x│", "└─┘"], lines(node, 3, 3), layout.class.name }
    end
  end

  test "a naturally measured horizontal asks for no more than max for an endless width" do
    inner = tree(W::Horizontal.new(grow: 1), label("a", width: Float::INFINITY))
    assert_equal 10, tree(W::Horizontal.new, inner).natural_width(10)
    assert_equal 11, tree(W::Horizontal.new, inner, label("b")).natural_width(10)
  end

  test "a vertical is naturally high enough for what its growing children share" do
    column = lambda do |*weights, **options|
      children = weights.zip(["a\nb\nc", "a"]).map { |weight, text| label(text, grow: weight) }
      tree(W::Vertical.new(**options), *children)
    end
    assert_equal 6, column.call(1, 1).natural_height(9)
    assert_equal 7, column.call(1, 1, gap: 1).natural_height(9)
    assert_equal 4, column.call(3, 1).natural_height(9)
    assert_equal %w[a b c a], lines(tree(W::Grid.new(columns: 1), column.call(3, 1)), 1, 4)
  end

  test "growing children with their own height or nothing in them add no height" do
    fixed = tree(W::Vertical.new, label("a\nb\nc", grow: 1), label("x", grow: 1, height: 3))
    assert_equal 6, fixed.natural_height(9)
    spaced = tree(W::Vertical.new, label("a"), label("", grow: 1), label("z"))
    assert_equal 3, spaced.natural_height(9)
    endless = tree(W::Vertical.new, tree(W::Vertical.new(grow: 1), label("x", height: Float::INFINITY)))
    assert_equal Float::INFINITY, endless.natural_height(9)
  end

  test "a fractional scroll_to is rounded down" do
    assert_equal scrolled(1, 2, *abcde.take(3), gap: 1), scrolled(1.5, 2, *abcde.take(3), gap: 1)
    assert_equal %w[c d e], scrolled(Float::INFINITY, 3, *abcde)
  end

  test "painting a huge height in a scrolling vertical costs only the rows in sight" do
    box = tree(W::Vertical.new(border: :single, height: 10**9, bg: :red), label("x"))
    node = tree(W::Vertical.new(scroll_to: 0), box)
    Timeout.timeout(2) { assert_equal ["┌─┐", "│x│", "│ │"], lines(node, 3, 3) }
    below = tree(W::Vertical.new(scroll_to: 1), box, label("z"))
    Timeout.timeout(2) { assert_equal ["│ │", "└─┘", "z"], lines(below, 3, 3) }
  end

  def long = "a very long name here"

  test "horizontal reserves the fixed widths before a long child" do
    row = tree(W::Horizontal.new, label(long), label("42", width: 3))
    assert_equal ["a very 42", "long", "name", "here"], lines(row, 10, 4)
    assert_equal 4, row.natural_height(10)
    between = tree(W::Horizontal.new(gap: 1), label("a" * 20, grow: 1), label("b" * 20), label("42", width: 2))
    assert_equal ["bbbbb 42"], lines(between, 9, 1).map(&:strip)
  end

  test "horizontal hands out in order when the fixed widths do not all fit" do
    row = tree(W::Horizontal.new, label("abcdef"), label("gh", width: 4), label("ij", width: 4))
    assert_equal ["abcdef"], lines(row, 6, 1)
    endless = tree(W::Horizontal.new, label("ab"), label("c", width: Float::INFINITY))
    assert_equal ["abc"], lines(endless, 6, 1)
  end

  test "vertical reserves the fixed heights before a long child" do
    column = tree(W::Vertical.new(gap: 1), label("aaaaa bbbbb ccccc ddddd"), label("status", height: 1))
    assert_equal ["aaaaa", "bbbbb", "", "status"], lines(column, 6, 4)
    assert_equal ["1", "2", "s"], lines(tree(W::Vertical.new, label("1\n2\n3\n4"), label("s", height: 1)), 1, 3)
  end

  test "an endless gap is not needed with a single child" do
    [W::Vertical, W::Horizontal].each do |layout|
      node = tree(layout.new(gap: Float::INFINITY), label("a"))
      assert_equal ["a"], lines(node, 3, 1), layout.name
      assert_equal [1, 1], [node.natural_width(3), node.natural_height(3)], layout.name
    end
    scrolled = tree(W::Vertical.new(gap: Float::INFINITY, scroll_to: 0), label("a"))
    assert_equal ["a"], lines(scrolled, 3, 1)
  end

  test "a scroll_to that is not a number counts as the start" do
    assert_equal %w[a b c], scrolled(Float::NAN, 3, *abcde)
  end

  test "sizes of a wrong type are refused at once" do
    %i[width height grow].each do |option|
      ["1", true].each do |value|
        error = assert_raise(ArgumentError) { label("x", option => value) }
        assert_equal "invalid #{option} #{value.inspect}", error.message
      end
      assert_equal ["x"], lines(label("x", option => nil), 1, 1)
    end
    assert_equal 0, label("x", grow: false).grow
    assert_equal 2, label("x", width: 5r / 2).width
    assert_raise(ArgumentError) { label("x", width: Complex(1, 1)) }
  end

  test "gaps, padding and scroll_to of a wrong type are refused at once" do
    %i[gap padding scroll_to].each do |option|
      ["1", true].each do |value|
        error = assert_raise(ArgumentError) { W::Vertical.new(option => value) }
        assert_equal "invalid #{option} #{value.inspect}", error.message
      end
      [nil, false, 1r, 1.5].each { |value| assert_nothing_raised { W::Vertical.new(option => value) } }
    end
  end

  test "scroll_to shows the child asked for past endless gaps" do
    [0, 1, 2].each do |index|
      node = tree(W::Vertical.new(scroll_to: index, gap: Float::INFINITY), label("a"), label("b"), label("c"))
      expected = index.zero? ? ["a", "", ""] : ["", "", %w[a b c][index]]
      assert_equal expected, lines(node, 3, 3), index.to_s
    end
    tall = tree(W::Vertical.new(scroll_to: 1, gap: Float::INFINITY), label("a"), label("1\n2\n3"))
    assert_equal %w[1 2], lines(tall, 1, 2)
  end

  test "a title of only spaces leaves the border unbroken and the width alone" do
    ["  ", " \u3000\u00A0 ", " \u200B "].each do |title|
      box = tree(W::Vertical.new(title: title), label("x"))
      assert_equal ["┌────┐", "│x   │", "└────┘"], lines(box, 6, 3), title.dump
      assert_equal 3, box.natural_width(20), title.dump
    end
  end

  test "a cut title loses the spaces at its end, a title that fits does not" do
    assert_equal ["┌ ab ─┐"], lines(W::Vertical.new(title: "ab cd"), 7, 1)
    assert_equal ["┌ ab  ─┐"], lines(W::Vertical.new(title: "ab "), 8, 1)
    assert_equal ["┌───┐"], lines(W::Vertical.new(title: " ab"), 5, 1)
  end

  # Records where it is drawn, and asks for `natural` cells each way.
  class Probe < W::Node
    attr_reader :area

    def initialize(natural, **options)
      super(**options)
      @natural = natural
    end

    def render(_canvas, rect) = @area = rect

    private

    def content_width(max) = [@natural, max].min
    def content_height(_width) = @natural
  end

  test "squeezed children take no gap from the fixed ones" do
    %i[height width].each do |side|
      layout = side == :height ? W::Vertical : W::Horizontal
      probes = [[3], [3, 3], [20], [3, 3]].map { |natural, fixed| Probe.new(natural, side => fixed) }
      node = tree(layout.new(gap: 1), *probes)
      paint(node, *(side == :height ? [1, 11] : [11, 1]))
      assert_equal [2, 3, 0, 3], probes.map { |probe| probe.area.public_send(side) }, side.to_s
    end
  end

  test "fixed sizes are kept in place whenever they fit with all the gaps" do
    random = Random.new(8)
    builders = {
      vertical: [:height, ->(gap, probes) { tree(W::Vertical.new(gap: gap), *probes) }],
      horizontal: [:width, ->(gap, probes) { tree(W::Horizontal.new(gap: gap), *probes) }]
    }
    500.times do
      fixed = Array.new(random.rand(1..6)) { random.rand(3).zero? ? random.rand(1..5) : nil }
      naturals = fixed.map { random.rand(0..20) }
      gap = random.rand(0..3)
      total = fixed.compact.sum + (gap * (fixed.size - 1)) + random.rand(0..12)
      next if total.zero?

      builders.each do |name, (side, build)|
        probes = fixed.zip(naturals).map { |size, natural| Probe.new(natural, side => size, grow: random.rand(2)) }
        paint(build.call(gap, probes), *(side == :height ? [1, total] : [total, 1]))
        assert_kept(probes.map(&:area), fixed, side, total, "#{name} #{fixed} #{naturals} #{gap} #{total}")
      end
      { width: :columns, height: :rows }.each do |side, tracks|
        kinds = fixed.map { |size| size || %i[auto grow].sample(random: random) }
        probes = naturals.map { |natural| Probe.new(natural) }
        options = tracks == :rows ? { columns: [1], rows: kinds } : { columns: kinds }
        paint(tree(W::Grid.new(gap: gap, **options), *probes), *(side == :height ? [1, total] : [total, 30]))
        assert_kept(probes.map(&:area), fixed, side, total, "grid #{tracks} #{kinds} #{naturals} #{gap} #{total}")
      end
    end
  end

  # Every fixed child has all its size inside the area, and no child starts before
  # the one ahead of it ends.
  def assert_kept(areas, fixed, side, total, message)
    at = side == :height ? :y : :x
    reach = 0
    areas.zip(fixed) do |area, size|
      next assert_nil(size, message) unless area

      extent = area.public_send(side)
      assert_operator area.public_send(at), :>=, reach, message if extent.positive?
      reach = area.public_send(at) + extent if extent.positive?
      next unless size

      assert_equal size, extent, message
      assert_operator reach, :<=, total, message
    end
  end

  test "a child of a horizontal squeezed to no width adds no height" do
    boxed = tree(W::Vertical.new(border: :single), label("x"))
    row = tree(W::Horizontal.new, label("aaaaaa"), boxed)
    assert_equal 1, row.natural_height(6)
    assert_equal ["aaaaaa", "below"], lines(tree(W::Vertical.new, row, label("below")), 6, 2)
    tall = tree(W::Horizontal.new, label("aaaaaa"), label("x", height: 4))
    assert_equal 1, tall.natural_height(6)
  end

  test "a child of a vertical hidden with height 0 adds no width" do
    column = tree(W::Vertical.new, label("ok"), label("a hidden detail", height: 0))
    assert_equal 2, column.natural_width(40)
  end

  test "a vertical gives a child hidden with width 0 no height" do
    [label("x", width: 0), W::Vertical.new(border: :single, width: 0)].each do |hidden|
      vertical = tree(W::Vertical.new, hidden, label("y"))
      assert_equal ["y", ""], lines(vertical, 3, 2)
      assert_equal 1, vertical.natural_height(3)
    end
  end

  test "a child with width 0 and a height of its own stays a spacer" do
    vertical = tree(W::Vertical.new, label("x", width: 0, height: 1), label("y"))
    assert_equal ["", "y"], lines(vertical, 3, 2)
    assert_equal 2, vertical.natural_height(3)
  end

  test "a horizontal gives a child hidden with height 0 no width" do
    horizontal = tree(W::Horizontal.new, label("hidden", height: 0), label("y"))
    assert_equal ["y"], lines(horizontal, 8, 1)
    assert_equal 1, horizontal.natural_width(20)
  end

  test "a child with height 0 and a width of its own stays a spacer" do
    horizontal = tree(W::Horizontal.new, label("x", height: 0, width: 2), label("y"))
    assert_equal ["  y"], lines(horizontal, 4, 1)
    assert_equal 3, horizontal.natural_width(20)
  end

  test "a hidden child of a vertical gets no gap" do
    hidden = -> { label("b", height: 0) }
    [[label("a"), hidden.(), label("c")], [hidden.(), label("a"), label("c")],
     [label("a"), label("c"), hidden.()], [label("a"), hidden.(), label("x", width: 0), label("c")]].each do |children|
      vertical = tree(W::Vertical.new(gap: 1), *children)
      assert_equal ["a", "", "c", ""], lines(vertical, 1, 4)
      assert_equal 3, vertical.natural_height(1)
    end
    none = tree(W::Vertical.new(gap: 1), hidden.(), hidden.())
    assert_equal 0, none.natural_height(1)
    assert_equal [], lines(none, 1, 1)
  end

  test "a hidden child of a horizontal gets no gap" do
    hidden = -> { label("b", width: 0) }
    [[label("a"), hidden.(), label("c")], [hidden.(), label("a"), label("c")],
     [label("a"), label("c"), hidden.()], [label("a"), hidden.(), label("x", height: 0), label("c")]].each do |children|
      horizontal = tree(W::Horizontal.new(gap: 2), *children)
      assert_equal ["a  c"], lines(horizontal, 5, 1)
      assert_equal 4, horizontal.natural_width(20)
      assert_equal 1, horizontal.natural_height(20)
    end
    none = tree(W::Horizontal.new(gap: 2), hidden.(), hidden.())
    assert_equal 0, none.natural_width(20)
    assert_equal [], lines(none, 1, 1)
  end

  test "a hidden child takes no share of the leftover space" do
    vertical = tree(W::Vertical.new, label("x", width: 0, grow: 1), label("a", grow: 1), label("b"))
    assert_equal ["a", "", "", "b"], lines(vertical, 1, 4)
    horizontal = tree(W::Horizontal.new, label("x", height: 0, grow: 1), label("a", grow: 1), label("b"))
    assert_equal ["a  b"], lines(horizontal, 4, 1)
  end

  test "a hidden growing child does not inflate the natural size" do
    vertical = tree(W::Vertical.new, label("x", width: 0, grow: 3), label("a", grow: 1))
    assert_equal 1, vertical.natural_height(3)
    horizontal = tree(W::Horizontal.new, label("x", height: 0, grow: 3), label("a", grow: 1))
    assert_equal 1, horizontal.natural_width(20)
  end

  test "min and max bound the natural and the fixed size" do
    text = label("abcdef", max_width: 3, min_height: 4)
    assert_equal [3, 4], [text.natural_width(20), text.natural_height(3)]
    assert_equal 5, label("a", min_width: 5).natural_width(20)
    fixed = label("a", width: 9, max_width: 4.9, height: 1, min_height: 2)
    assert_equal [4, 2], [fixed.width, fixed.height]
    assert_equal 6, label("a", min_width: 6, max_width: 2).natural_width(20)
    assert_equal 0, label("a", max_width: -3).natural_width(20)
    assert_equal ["abc", "def"], lines(tree(W::Vertical.new, label("abcdef", max_width: 3)), 9, 2)
  end

  test "min and max of a wrong type are refused at once" do
    %i[min_width max_width min_height max_height].each do |option|
      error = assert_raise(ArgumentError) { label("x", option => "3") }
      assert_match(/#{option}/, error.message)
      assert_raise(ArgumentError) { W::Vertical.new(option => :wide) }
    end
  end

  test "across a layout a child fills its cell up to its maximum, and never goes beyond it" do
    narrow = tree(W::Vertical.new, label("abcdefgh", max_width: 3), label("z", min_width: 9, align: :right))
    assert_equal ["abc", "def", "gh", "    z"], lines(narrow, 5, 4)
    assert_equal 4, narrow.natural_height(5)
    row = tree(W::Horizontal.new, label("a\nb\nc", max_height: 2, width: 1), label("d\ne\nf", min_height: 9))
    assert_equal ["ad", "be", " f"], lines(row, 2, 3)
    grid = tree(W::Grid.new(columns: [6], rows: [3]), label("abcdef", max_width: 4, max_height: 1))
    assert_equal ["abcd", "", ""], lines(grid, 6, 3)
  end

  test "a layer of an overlay is bounded, the one that fills too, within the overlay" do
    under = tree(W::Overlay.new, label("x" * 20, max_width: 4, max_height: 2))
    assert_equal ["", " xxxx", " xxxx", ""], lines(under, 6, 4)
    floating = tree(W::Overlay.new(align: :left, valign: :top), label(""), label("ab", min_width: 9, max_height: 0, min_height: 2))
    assert_equal ["ab", ""], lines(floating, 4, 3).take(2)
    assert_equal 4, floating.children.last.width_in(4)
  end

  test "auto tracks of a grid take the bounded sizes of their cells" do
    grid = tree(W::Grid.new(columns: %i[auto auto]), label("abcdef", max_width: 3), label("z", min_height: 2))
    assert_equal ["abcz", "def", ""], lines(grid, 8, 3)
    assert_equal [4, 2], [grid.natural_width(8), grid.natural_height(8)]
  end

  test "a maximum of 0 hides a widget, unless its minimum is above 0" do
    %i[max_width max_height].each do |option|
      assert_predicate label("x", option => 0), :hidden?
      assert_not_predicate label("x", option => 0, option.to_s.sub("max", "min").to_sym => 1), :hidden?
    end
    column = tree(W::Vertical.new(gap: 1), label("a"), label("h", max_width: 0), label("g", max_height: 0), label("b"))
    assert_equal ["a", "", "b"], lines(column, 1, 3)
    assert_equal 3, column.natural_height(1)
    spaced = tree(W::Vertical.new, label("a"), label("h", max_width: 0, height: 2), label("b"))
    assert_equal ["a", "", "", "b"], lines(spaced, 1, 4)
  end

  def widths_in(total, *options, **layout)
    probes = options.map { |each| probe(**each) }
    paint(tree(W::Horizontal.new(**layout), *probes), total, 1)
    probes.map { |probe| probe.area&.width || 0 }
  end

  test "what a growing child can't take for its maximum goes to the others" do
    assert_equal [30, 70], widths_in(100, { grow: 1, max_width: 30 }, { grow: 2 })
    assert_equal [20, 40], widths_in(60, { grow: 1, max_width: 30 }, { grow: 2 })
    assert_equal [2, 4, 4], widths_in(10, { grow: 1, max_width: 2 }, { grow: 1, max_width: 4 }, { grow: 1 })
    assert_equal [3, 3, 3], widths_in(10, *[{ grow: 1, max_width: 3 }] * 3)
    assert_equal [5, 5], widths_in(10, { grow: Float::INFINITY, max_width: 5 }, { grow: 1 })
  end

  test "a growing child gets its minimum and the others share the rest" do
    assert_equal [6, 2, 2], widths_in(10, { grow: 1, min_width: 6 }, { grow: 1 }, { grow: 1 })
    assert_equal [4, 3], widths_in(7, { grow: 1, min_width: 4 }, { grow: 1 })
    assert_equal [8, 1, 1], widths_in(10, { grow: 1, min_width: 8 }, { grow: 1, min_width: 1 }, { grow: 1, max_width: 3 })
  end

  test "a minimum is kept as a fixed size is when space is short" do
    assert_equal [4, 6], widths_in(10, { natural_width: 20 }, { min_width: 6 })
    assert_equal [3, 4, 3], widths_in(10, { natural_width: 20 }, { grow: 1, min_width: 4 }, { width: 3 })
    assert_equal [2, 7], widths_in(10, { natural_width: 20, min_width: 2 }, { natural_width: 2, min_width: 7 }, gap: 1)
    # Not all of them fit, so the children get the room in order.
    assert_equal [8, 2], widths_in(10, { min_width: 8 }, { min_width: 8 })
    column = tree(W::Vertical.new, label("a\nb\nc\nd"), label("z", min_height: 1))
    assert_equal %w[a b z], lines(column, 1, 3)
    bar = tree(W::Vertical.new, label("a\nb\nc\nd", grow: 1), label("z", grow: 1, min_height: 2))
    assert_equal ["a", "z", ""], lines(bar, 1, 3)
  end

  test "a parent's natural size allows for the bounds of its children" do
    row = ->(*options) { tree(W::Horizontal.new, *options.map { |each| probe(**each) }).natural_width(200) }
    assert_equal 33, row.({ grow: 1, min_width: 30, natural_width: 3 }, { grow: 1, natural_width: 3 })
    assert_equal 25, row.({ grow: 1, max_width: 5, natural_width: 9 }, { grow: 1, natural_width: 20 })
    assert_equal 30, row.({ min_width: 30, natural_width: 3 })
    assert_equal 10, row.({ grow: 1, max_width: 5, natural_width: 9 }, { grow: 3, max_width: 5, natural_width: 9 })
    boxed = tree(W::Vertical.new(border: :single, max_width: 6), label("abcdefgh"))
    assert_equal [6, 4], [boxed.natural_width(20), boxed.natural_height(boxed.width_in(20))]
    assert_equal 8, tree(W::Vertical.new, label("abcdefgh", max_width: 4), label("a", min_width: 8)).natural_width(20)
    assert_equal 5, tree(W::Vertical.new, label("a", min_height: 3), label("b\nc\nd", max_height: 2)).natural_height(9)
  end

  def random_bounds(random, axis)
    options = { grow: [0, 0, 1, 2, 0.3].sample(random: random), "natural_#{axis}": random.rand(0..10) }
    { "min_#{axis}": 0..8, "max_#{axis}": 0..12, "#{axis}": 0..8 }.each do |name, range|
      options[name] = random.rand(range) if random.rand(4).zero?
    end
    options.transform_keys(&:to_sym)
  end

  test "random bounds are kept and no cell is lost, across and down" do
    random = Random.new(9)
    { width: W::Horizontal, height: W::Vertical }.each do |axis, layout|
      1500.times do
        total = random.rand(0..40)
        gap = random.rand(3) == 0 ? 1 : 0
        children = Array.new(random.rand(1..5)) { probe(**random_bounds(random, axis)) }
        paint(tree(layout.new(gap: gap), *children), *(axis == :width ? [total, 1] : [1, total]))
        assert_bounded(children, axis, total, gap)
      end
    end
  end

  def assert_bounded(children, axis, total, gap)
    parts = children.reject(&:hidden?)
    sizes = parts.map { |child| child.area&.public_send(axis) || 0 }
    mins = parts.map { |child| child.public_send(:"min_#{axis}") }
    fixed = parts.map { |child| child.public_send(axis) }
    message = -> { "#{axis} #{total} gap #{gap}: #{children.map(&:inspect)} gave #{sizes}" }
    areas = parts.filter_map(&:area)
    start = axis == :width ? :x : :y
    areas.each_cons(2) { |a, b| assert_operator a.public_send(start) + a.public_send(axis), :<=, b.public_send(start), message }
    assert_operator sizes.sum, :<=, total, message
    parts.zip(sizes) do |child, size|
      max = child.public_send(:"max_#{axis}")
      assert_operator size, :<=, [max, child.public_send(:"min_#{axis}").to_i].max, message if max
    end
    gaps = gap * [parts.size - 1, 0].max
    return unless parts.zip(mins, fixed).sum { |_, min, own| own || min || 0 } + gaps <= total

    parts.zip(sizes, mins, fixed) do |_, size, min, own|
      assert_equal own, size, message if own
      assert_operator size, :>=, min, message if min
    end
    hungry = parts.zip(sizes).any? do |child, size|
      max = child.public_send(:"max_#{axis}")
      child.grow.positive? && !child.public_send(axis) && (!max || size < [max, child.public_send(:"min_#{axis}").to_i].max)
    end
    # The gaps of children squeezed to nothing can reach past the end.
    assert_operator sizes.sum + gaps, :>=, total, message if hungry
  end
end

class LayoutFocusTest < AppTestCase
  Files = Kudamono.app do
    state log: []
    view do
      button("top", name: :top) { state.log << :top }
      vertical name: :files, fg: (:cyan if focused?(:files)) do
        label "file"
        button("open", name: :open) { state.log << :open }
      end
    end
  end

  test "a named layout is a tab stop before what is inside it" do
    screen = start(Files)
    seen = 4.times.map do
      focused = %i[top files open].find { |name| screen.app.focused?(name) }
      screen.press(:tab)
      focused
    end
    assert_equal %i[top files open top], seen
  end

  test "the first focusable named layout has the focus and is told so while building" do
    screen = start do
      view { vertical(name: "list") { label "x", reverse: focused?(:list) } }
    end
    assert_true screen.app.focused?(:list)
    assert_true screen.style_at("x").reverse
  end

  test "every layout takes a name, and a hidden one is out of reach" do
    screen = start do
      view do
        vertical(name: :gone, height: 0) { label "x" }
        horizontal(name: :row) { label "a" }
        grid(name: :cells, columns: 1) { label "b" }
        overlay(name: :stack) { label "c" }
        vertical(name: nil) { label "d" }
      end
    end
    seen = 4.times.map do
      focused = %i[gone row cells stack].find { |name| screen.app.focused?(name) }
      screen.press(:tab)
      focused
    end
    assert_equal %i[row cells stack row], seen
  end

  Chain = Kudamono.app do
    state log: [], field: ""
    on("a", "b", "c", "d") { |key| state.log << [:app, key] }
    on(:paste) { |text| state.log << [:app, text] }
    view do
      outer = ->(text) { state.log << [:outer, text] }
      vertical keys: { %w[a b c] => outer, paste: outer } do
        vertical name: :list, keys: { %w[a b] => ->(key) { state.log << [:list, key] } } do
          input :field
        end
        button("other", name: :other) {}
      end
    end
  end

  test "keys go from the focused widget out through the layouts to the app" do
    screen = start(Chain)
    screen.press(:tab) # the input
    screen.press("a")
    assert_equal ["a", []], [screen.state.field, screen.state.log]
    screen.app.focus(:list)
    screen.deliver
    screen.press(%w[a b c d])
    assert_equal [[:list, "a"], [:list, "b"], [:outer, "c"], [:app, "d"]], screen.state.log
    screen.state.log.clear
    screen.app.focus(:other)
    screen.deliver
    screen.press("a", "d")
    assert_equal [[:outer, "a"], [:app, "d"]], screen.state.log
  end

  test "a focused input takes a paste before the layouts do" do
    screen = start(Chain)
    screen.press(:tab)
    screen.paste("zz")
    assert_equal ["zz", []], [screen.state.field, screen.state.log]
    screen.press(:shift_tab)
    screen.paste("yy")
    assert_equal [[:outer, "yy"]], screen.state.log
  end

  test "no layout's keys run while nothing has the focus" do
    screen = start(Chain)
    screen.app.focus(nil)
    screen.deliver
    screen.press("a")
    screen.paste("p")
    assert_equal [[:app, "a"], [:app, "p"]], screen.state.log
  end

  test "keys take what on takes, later ones win and nil or false leave a key unbound" do
    app = Kudamono.app do
      state log: []
      on { |key| state.log << [:app, key] }
      view do
        vertical keys: { (1..3) => ->(key) { state.log << key }, 2 => nil, "3" => false,
                         "enter" => -> { state.log << :enter }, :ctrl_h => -> { state.log << :back },
                         Set[%i[up k]] => -> { state.log << :up },
                         "q" => -> { state.log << 1 }, ["q"] => -> { state.log << 2 } } do
          button("x", name: :x) {}
        end
      end
    end
    screen = start(app)
    screen.press("1", "2", "3", :enter, :backspace, :up, "k", "q")
    assert_equal ["1", [:app, "2"], [:app, "3"], :back, :up, :up, 2], screen.state.log
  end

  test "key blocks may be procs, lambdas, methods and names of methods" do
    app = Kudamono.app do
      state log: []
      define_method(:delete) { |key| state.log << [:delete, key] }
      define_method(:bare) { state.log << :bare }
      define_method(:secret) { state.log << :secret }
      private :secret
      view do
        vertical keys: { "a" => proc { |key| state.log << key }, "b" => -> { state.log << :lambda },
                         "c" => method(:delete), "d" => :delete, "e" => :bare, "f" => :secret,
                         "g" => ->(*keys) { state.log << keys } } do
          button("x", name: :x) {}
        end
      end
    end
    screen = start(app)
    screen.press(%w[a b c d e f g])
    assert_equal ["a", :lambda, [:delete, "c"], [:delete, "d"], :bare, :secret, ["g"]], screen.state.log
  end

  test "keys refuses what is not a hash of blocks, in every layout" do
    [{ keys: 5 }, { keys: false }, { keys: [["a", -> {}]] }, { keys: { "a" => 5 } }, { keys: { "a" => true } },
     { keys: { (1..) => -> {} } }].each do |options|
      %i[vertical horizontal overlay].each do |word|
        assert_raise(ArgumentError, "#{word} #{options}") { start { view { public_send(word, **options) } } }
      end
      assert_raise(ArgumentError) { start { view { grid(columns: 1, **options) } } }
    end
    error = assert_raise(ArgumentError) { start { view { vertical(keys: { "a" => 5 }) } } }
    assert_equal "keys needs blocks, not 5", error.message
  end

  test "keys without a name does not make a layout focusable, and works around buttons" do
    app = Kudamono.app do
      state open: true
      view do
        grid columns: 1, keys: { esc: -> { state.open = false } } do
          button("Yes", name: :yes) {} if state.open
          label "closed" unless state.open
        end
      end
    end
    screen = start(app)
    assert_true screen.app.focused?(:yes)
    screen.press(:esc)
    assert_false screen.state.open
    screen.press(:esc)
    assert_match "closed", screen.to_s
  end

  test "a key block may quit or remove its layout" do
    app = Kudamono.app do
      state gone: false
      view do
        horizontal keys: { "q" => :quit } do
          vertical(name: :list, keys: { "x" => -> { state.gone = true } }) { label "list" } unless state.gone
          button("ok", name: :ok) {}
        end
      end
    end
    screen = start(app)
    screen.press("x")
    assert_true screen.app.focused?(:ok)
    screen.press("q")
    assert_false screen.running?
  end

  test "a dialog covers a named list and gives it the focus back" do
    app = Kudamono.app do
      state dialog: false, log: []
      view do
        overlay do
          vertical name: :list, keys: { "d" => -> { state.dialog = true } } do
            button("row", name: :row) {}
          end
          if state.dialog
            vertical(title: "Sure?", keys: { esc: -> { state.dialog = false } }) { button("yes", name: :yes) {} }
          end
        end
      end
    end
    screen = start(app)
    screen.press("d")
    assert_true screen.app.focused?(:yes)
    screen.press("d")
    screen.press(:esc)
    assert_true screen.app.focused?(:list)
  end

  test "of layouts and inputs with the same name the first has the focus" do
    app = Kudamono.app do
      state q: "", log: []
      view do
        vertical(name: :q, keys: { "a" => -> { state.log << :outer } }) do
          vertical(name: :inner, keys: { "a" => -> { state.log << :inner } }) { input :q }
        end
      end
    end
    screen = start(app)
    screen.press("a")
    screen.press(:tab, "a")
    assert_equal [%i[outer inner], ""], [screen.state.log, screen.state.q]
    screen.press(:tab)
    assert_true screen.app.focused?(:q)
  end
end

class CountedListTest < AppTestCase
  # Heights of the rows, in a cycle: fixed or natural, never less than 1.
  HEIGHTS = [[1], [2, 1, 3], [1, 1, 7]].freeze

  Lists = Kudamono.app do
    state counted: false, count: 12, scroll: nil, heights: [1], fixed: false, gap: 0, padding: 0, border: nil,
          height: 5, name: nil

    define_method(:row) do |index|
      lines = state.heights[index % state.heights.size]
      text = Array.new(lines) { |line| "#{index}.#{line}" }.join("\n")
      state.fixed ? label(text, height: lines) : label(text)
    end

    view do
      options = { gap: state.gap, padding: state.padding, border: state.border, scroll_to: state.scroll,
                  height: state.height, name: state.name }
      if state.counted
        vertical(count: state.count, **options) { |index| row(index) }
      else
        vertical(**options) { state.count.times { |index| row(index) } }
      end
    end
  end

  test "a counted list looks just like the whole one" do
    screen = start(Lists, width: 12, height: 6)
    scrolls = [nil, -3, 0, 1, 2.7, 5, 9, 11, 40, Float::NAN, Float::INFINITY]
    shapes = [0, 1, 4, 12].product([0, 1], [0, 1], [nil, :single], [1, 4, 6, nil])
    different = shapes.each_with_index.filter_map do |(count, gap, padding, border, height), number|
      state = screen.state
      state.count = count
      state.gap = gap
      state.padding = padding
      state.border = border
      state.height = height
      state.heights = HEIGHTS[number % 3]
      state.fixed = (number % 2).zero?
      wrong = scrolls.reject { |scroll| drawn(screen, scroll, false) == drawn(screen, scroll, true) }
      [count, gap, padding, border, height, state.heights, state.fixed, wrong] unless wrong.empty?
    end
    assert_equal [], different
  end

  test "a named counted list stays where the whole one would, wherever it is walked" do
    random = Random.new(1)
    different = 60.times.filter_map do |walk|
      screens = [false, true].map { |counted| start(Lists, width: 12, height: 6).tap { |s| s.state.counted = counted } }
      setup = { name: :list, count: 30, scroll: 0, gap: walk % 2, border: (:single if walk % 4 > 1),
                heights: HEIGHTS[walk % 3], fixed: walk % 8 > 3 }
      history = [setup] + Array.new(25) { step(random, setup) }
      wrong = history.index do |changes|
        screens.map { |screen| changed(screen, changes) }.uniq.size > 1
      end
      [walk, history.take(wrong + 1)] if wrong
    end
    assert_equal [], different.take(1)
  end

  test "a long list builds only what can be in sight" do
    app = Kudamono.app do
      state calls: [], selected: 0
      view do
        vertical(count: 1_000_000, scroll_to: state.selected) do |index|
          state.calls << index
          label "item #{index}"
        end
      end
    end
    screen = start(app, width: 20, height: 5)
    assert_operator screen.state.calls.size, :<=, 10
    screen.state.calls.clear
    screen.state.selected = 500_000
    screen.deliver
    assert_equal (499_996..500_004).to_a, screen.state.calls
    assert_match "item 500000", screen.to_s
  end

  test "count is an Integer of 0 or more, and only for vertical" do
    [-1, 1.5, "3", false].each do |count|
      assert_raise(ArgumentError, count.inspect) { start { view { vertical(count: count) { label "x" } } } }
    end
    %i[horizontal overlay].each do |word|
      error = assert_raise(ArgumentError) { start { view { public_send(word, count: 1) } } }
      assert_match "unknown option :count", error.message
    end
    assert_equal "", start { view { vertical(count: 0) { |i| label i } } }.to_s.strip
    assert_equal "nil", start { view { vertical(count: nil) { |i| label i.inspect } } }.to_s.strip
  end

  test "each call adds exactly one widget" do
    none = proc { view { vertical(count: 3) { |_| nil } } }
    two = proc { view { vertical(count: 3) { |i| 2.times { label i } } } }
    { 0 => none, 2 => two }.each do |added, app|
      error = assert_raise(Kudamono::Error) { start(&app) }
      assert_match(/index 0 added #{added}\b/, error.message)
    end
  end

  test "a symbol block names a method, which only gets the index it needs" do
    screen = start do
      define_method(:row) { |index| label "row #{index}" }
      define_method(:dash) { label "-" }
      view do
        vertical(count: 2, &:row)
        vertical(count: 2, &:dash)
        vertical(count: 1, &-> { label "lambda" })
      end
    end
    assert_equal "row 0\nrow 1\n-\n-\nlambda", screen.to_s.rstrip
  end

  test "a failed row leaves the containers in order" do
    screen = start do
      view do
        begin
          vertical(count: 3) { |_| vertical { raise "no" } }
        rescue RuntimeError
          label "after"
        end
      end
    end
    assert_equal "after", screen.to_s.strip
  end

  test "rows have buttons, inputs and keys, nested in other layouts" do
    app = Kudamono.app do
      state log: [], selected: 0, a: "", b: ""
      view do
        overlay do
          horizontal do
            vertical(count: 2, name: :list, grow: 1, keys: { "x" => -> { state.log << :list } }) do |i|
              horizontal(keys: { "y" => -> { state.log << i } }) do
                button("go#{i}", name: :"go#{i}") { state.log << :"go#{i}" }
                input(%i[a b][i])
              end
            end
          end
        end
      end
    end
    screen = start(app)
    screen.press(:tab, :enter, "x", "y", :tab, "z")
    assert_equal [:go0, :list, 0], screen.state.log
    screen.press(:tab, "y")
    assert_equal ["z", 1], [screen.state.a, screen.state.log.last]
  end

  test "an unnamed button stays the same one as the rows built move" do
    app = Kudamono.app do
      state selected: 50, log: []
      on(:down) { state.selected += 1 }
      view do
        vertical(count: 100, scroll_to: state.selected) do |i|
          button(i.to_s) { state.log << i }
        end
      end
    end
    screen = start(app, height: 4)
    3.times { screen.press(:tab) }
    screen.press(:enter)
    screen.press(:down, :down)
    screen.press(:enter)
    assert_equal screen.state.log.first, screen.state.log.last
  end

  private

  # A move of the target, mostly, or a change of the area or of the list.
  def step(random, walked)
    case random.rand(10)
    when 0 then { height: [1, 3, 4, 6, nil].sample(random: random) }
    when 1 then { count: walked[:count] = [0, 2, 9, 30].sample(random: random) }
    when 2, 3 then { scroll: walked[:scroll] = random.rand(walked[:count] + 1) }
    else
      to = walked[:scroll] + [-2, -1, 1, 2].sample(random: random)
      { scroll: walked[:scroll] = to.clamp(0, walked[:count]) }
    end
  end

  def changed(screen, changes)
    changes.each { |name, value| screen.state[name] = value }
    screen.deliver.to_s
  end

  def drawn(screen, scroll, counted)
    screen.state.scroll = scroll
    screen.state.counted = counted
    screen.deliver
    screen.to_s
  end
end

class ListPositionTest < AppTestCase
  List = Kudamono.app do
    state selected: 0, count: 20, name: :list, shown: true, query: "", height: 4
    view do
      input :query
      if state.shown
        vertical(name: state.name, scroll_to: state.selected, height: state.height) do
          state.count.times { |i| label "row #{i}", reverse: i == state.selected }
        end
      end
    end
  end

  def shown(screen, **changes)
    changes.each { |name, value| screen.state[name] = value }
    screen.deliver.to_s.scan(/row (\d+)/).flatten.map(&:to_i)
  end

  test "a named list moves only as far as needed to show its target" do
    screen = start(List, height: 6)
    assert_equal [0, 1, 2, 3], shown(screen)
    assert_equal [4, 5, 6, 7], shown(screen, selected: 7)
    assert_equal [4, 5, 6, 7], shown(screen, selected: 5)
    assert_equal [4, 5, 6, 7], shown(screen, selected: 4)
    assert_equal [3, 4, 5, 6], shown(screen, selected: 3)
    assert_equal [6, 7, 8, 9], shown(screen, selected: 9)
  end

  test "a list without a name keeps the target at the bottom" do
    screen = start(List, height: 6)
    shown(screen, name: nil, selected: 7)
    assert_equal [2, 3, 4, 5], shown(screen, selected: 5)
  end

  test "a list leaves no room below its last child when there is more above" do
    screen = start(List, height: 10)
    assert_equal [16, 17, 18, 19], shown(screen, selected: 19)
    assert_equal [13, 14, 15, 16], shown(screen, selected: 16, count: 17)
    assert_equal [11, 12, 13, 14, 15, 16], shown(screen, height: 6)
    assert_equal [0, 1, 2], shown(screen, selected: 0, count: 3)
    assert_equal [0, 1, 2, 3, 4, 5], shown(screen, count: 20)
  end

  test "a list that left the view starts afresh" do
    screen = start(List, height: 6)
    shown(screen, selected: 9)
    shown(screen, selected: 6)
    assert_equal [6, 7, 8, 9], shown(screen)
    shown(screen, shown: false)
    assert_equal [3, 4, 5, 6], shown(screen, shown: true)
  end

  test "a list and an input of the same name do not share their memory" do
    screen = start(List, height: 6)
    screen.type("abc")
    screen.press(:left)
    shown(screen, name: :query, selected: 9)
    assert_equal [6, 7, 8, 9], shown(screen, selected: 6)
    screen.type("x")
    assert_equal "abxc", screen.state.query
    assert_equal [6, 7, 8, 9], shown(screen)
  end

  test "a named list with hidden rows remembers its place and reports clicks among all rows" do
    app = Kudamono.app do
      state selected: 0, hidden: [1, 3, 5], clicked: nil
      view do
        vertical(name: :list, scroll_to: state.selected, keys: { click: ->(row) { state.clicked = row } }) do
          20.times { |i| label "row #{i}", height: (0 if state.hidden.include?(i)) }
        end
      end
    end
    screen = start(app, height: 4)
    shown = lambda do |**changes|
      changes.each { |name, value| screen.state[name] = value }
      screen.deliver.to_s.scan(/row (\d+)/).flatten.map(&:to_i)
    end
    assert_equal [6, 7, 8, 9], shown.(selected: 9)
    assert_equal [6, 7, 8, 9], shown.(selected: 7)
    # A row hidden above the list does not move it.
    assert_equal [6, 7, 8, 9], shown.(hidden: [0, 1, 2, 3, 5])
    screen.click("row 8")
    assert_equal 8, screen.state.clicked
  end

  test "drawing again shows the same, and a click on a row in sight does not move the list" do
    app = Kudamono.app do
      state selected: 0
      view do
        vertical(count: 100, name: :list, scroll_to: state.selected,
                 keys: { click: ->(row) { state.selected = row } }) do |i|
          label "row #{i}", reverse: i == state.selected
        end
      end
    end
    screen = start(app, height: 5)
    screen.state.selected = 50
    screen.deliver
    screen.state.selected = 48
    before = screen.deliver.to_s
    assert_equal before, screen.deliver.to_s
    screen.click("row 46")
    assert_equal [46, before], [screen.state.selected, screen.to_s]
    screen.click("row 50")
    assert_equal [50, before], [screen.state.selected, screen.to_s]
  end
end
