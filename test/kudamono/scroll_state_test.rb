# frozen_string_literal: true

require "test_helper"

class ScrollStateTest < Test::Unit::TestCase
  def setup
    @scroll = Kudamono::Widgets::ScrollState.new
  end

  # A draw of `content` rows in an area of `visible`, from `anchor`.
  def draw(content, visible, anchor = 0, sticky: false, before: 0, after: 0)
    max = [content - visible, 0].max
    offset = @scroll.settle(anchor, max, visible, sticky: sticky)
    @scroll.drawn(offset, max, visible, before: before, after: after, sticky: sticky)
    offset
  end

  test "moves are settled by the next draw, each within the content" do
    assert_equal 0, draw(20, 5)
    %i[down down page_down up].each { |key| assert_true @scroll.take(key) }
    assert_equal 5, draw(20, 5)
    @scroll.push(100)
    @scroll.push(-2)
    assert_equal 13, draw(20, 5, 5)
    assert_equal 13, draw(20, 5, 13)
  end

  test "a key that cannot move is not taken, going by the last draw and what came since" do
    assert_false @scroll.take(:down), "nothing is known before a draw"
    draw(3, 5)
    Kudamono::Widgets::ScrollState::KEYS.each { |key| assert_false @scroll.take(key), key.to_s }
    draw(7, 5)
    assert_false @scroll.take(:up)
    assert_true @scroll.take(:end)
    assert_false @scroll.take(:down)
    assert_true @scroll.take(:up)
    assert_true @scroll.take(:up)
    assert_false @scroll.take(:up)
    assert_true @scroll.take(:down)
    assert_equal 1, draw(7, 5)
  end

  test "a page is the area less a row, and at least one" do
    draw(20, 1)
    @scroll.take(:page_down)
    assert_equal 1, draw(20, 1)
  end

  test "a sticky one follows the end until it is scrolled up, and again from there" do
    assert_equal 5, draw(10, 5, sticky: true)
    assert_equal 7, draw(12, 5, 5, sticky: true)
    @scroll.take(:up)
    assert_equal 6, draw(12, 5, 7, sticky: true)
    assert_equal 6, draw(15, 5, 6, sticky: true)
    @scroll.take(:end)
    assert_equal 10, draw(15, 5, 6, sticky: true)
    assert_equal 12, draw(17, 5, 10, sticky: true)
  end

  test "one that is not sticky stays at the start of a growing list" do
    draw(3, 5)
    assert_equal 0, draw(30, 5)
  end

  test "rows that were not built can be moved to" do
    draw(5, 5, before: 3)
    assert_true @scroll.take(-4)
  end

  test "a focus moves only once" do
    assert_equal [true, false, false, true], [:a, :a, nil, :a].map { |key| !!@scroll.focus_moved?(key) }
  end

  test "the children to build are those around where it is, or the end it follows" do
    position = {}
    # A screen more further down, as Tab can go on from a row that a draw has just shown.
    assert_equal 0...21, @scroll.window(100, 10, false, position)
    assert_equal 89...100, @scroll.window(100, 10, true, position)
    assert_equal 39...71, @scroll.window(100, 10, false, { first: 50 })
    @scroll.push(3)
    assert_equal 36...74, @scroll.window(100, 10, false, { first: 50 })
    @scroll.push(:home)
    assert_equal 0...21, @scroll.window(100, 10, true, { first: 50 })
    assert_equal 0...0, @scroll.window(0, 10, false, position)
  end

  test "a very long way counts a row for each child, so that few are built" do
    position = { first: 5000, cut: 2 }
    @scroll.push(-1000)
    built = @scroll.window(10_000, 10, false, position)
    assert_equal 4010, position[:first]
    assert_operator built.size, :<, 70
    assert_include built, 4000
  end
end
