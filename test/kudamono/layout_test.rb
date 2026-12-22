# frozen_string_literal: true

require "widget_helper"

class LayoutTest < WidgetTestCase
  test "text accepts any object, wraps and aligns" do
    assert_equal ["42", ""], lines(text(42), 5, 2)
    assert_equal ["ab", "cd"], lines(text("ab cd"), 3, 2)
    assert_equal ["ab c", ""], lines(text("ab cd", wrap: false), 4, 2)
    assert_equal ["    ab"], lines(text("ab", align: :right), 6, 1)
    assert_equal ["  ab"], lines(text("ab", align: :center), 6, 1)
    assert_raise(ArgumentError) { text("x", align: :middle) }
  end

  test "unknown options raise and name the option" do
    error = assert_raise(ArgumentError) { text("x", colour: :red) }
    assert_match(/colour/, error.message)
    assert_raise(ArgumentError) { W::Column.new(gapp: 1) }
  end

  test "column stacks children with a gap" do
    column = tree(W::Column.new(gap: 1), text("a"), text("b"))
    assert_equal ["a", "", "b"], lines(column, 3, 3)
    assert_equal 3, column.natural_height(3)
    assert_equal 1, column.natural_width(9)
  end

  test "row places children side by side" do
    row = tree(W::Row.new(gap: 2), text("ab"), text("c\nd"))
    assert_equal ["ab  c", "    d"], lines(row, 8, 2)
    assert_equal 2, row.natural_height(8)
    assert_equal 5, row.natural_width(20)
  end

  test "grow shares leftover space by weight and uses all of it" do
    row = tree(W::Row.new, text("aaaaaa", grow: 1, wrap: false), text("bbbbbbbbbbbb", grow: 2, wrap: false))
    assert_equal ["aaabbbbbbb"], lines(row, 10, 1)
  end

  test "spacer pushes what follows to the end" do
    row = tree(W::Row.new, text("a"), W::Spacer.new, text("z"))
    assert_equal ["a    z"], lines(row, 6, 1)
    column = tree(W::Column.new, W::Spacer.new, text("z"))
    assert_equal ["", "", "z"], lines(column, 1, 3)
  end

  test "fixed sizes win and overflow clips later children" do
    column = tree(W::Column.new, text("aaaa", width: 2, height: 2), text("b"), text("c"))
    assert_equal ["aa", "aa", "b"], lines(column, 4, 3)
    row = tree(W::Row.new, text("abcd"), text("ef"))
    assert_equal ["abc"], lines(row, 3, 1)
  end

  test "box draws a border with a title" do
    box = tree(W::Box.new(title: "Hi"), text("x"))
    assert_equal ["┌ Hi ──┐", "│x     │", "└──────┘"], lines(box, 8, 3)
    assert_equal 3, box.natural_height(8)
    assert_equal 6, box.natural_width(20)
  end

  test "box borders, padding and truncated titles" do
    assert_equal ["╭──╮", "╰──╯"], lines(W::Box.new(border: :round), 4, 2)
    assert_equal ["╔══╗", "╚══╝"], lines(W::Box.new(border: :double), 4, 2)
    assert_equal ["┏━━┓", "┗━━┛"], lines(W::Box.new(border: :thick), 4, 2)
    assert_equal ["┌ ab ┐"], lines(W::Box.new(title: "abcdef"), 6, 1)
    padded = tree(W::Box.new(padding: 1), text("x"))
    assert_equal ["┌───┐", "│   │", "│ x │", "│   │", "└───┘"], lines(padded, 5, 5)
    assert_raise(ArgumentError) { W::Box.new(border: :dotted) }
  end

  test "box style colours the border and title but not the content" do
    out = paint(tree(W::Box.new(title: "t", fg: :red), text("x")), 6, 3).diff(nil)
    assert_include out, "\e[0;31m┌ t ─┐"
    assert_include out, "\e[0mx"
  end

  test "background fills the area of a widget" do
    out = paint(tree(W::Row.new(bg: :blue), text("a")), 3, 1).diff(nil)
    assert_include out, "\e[0;44ma  "
  end

  test "tiny sizes never crash" do
    node = tree(W::Column.new(gap: 1),
                tree(W::Box.new(title: "世界", padding: 1), text("世界", grow: 1)),
                tree(W::Row.new(gap: 3), text("ab"), W::Spacer.new))
    [[0, 0], [1, 1], [1, 0], [0, 1], [2, 2], [3, 9]].each do |width, height|
      assert_nothing_raised { paint(node, width, height) }
      assert_nothing_raised { node.natural_height(width) + node.natural_width(width) }
    end
  end
end
