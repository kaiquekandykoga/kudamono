# frozen_string_literal: true

require "widget_helper"

class ListTest < WidgetTestCase
  def setup
    @state = Kudamono::State.new(selected: 0)
    @memory = {}
    @chosen = []
  end

  def list(items, on_enter: ->(*args) { @chosen << args }, **options)
    W::List.new(:selected, items, state: @state, memory: @memory, on_enter: on_enter, **options)
  end

  def press(key, items = %w[a b c d e f]) = list(items).handle(key)

  test "draws items and highlights the selection across the row" do
    node = list(%w[a b], fg: :red)
    assert_equal %w[a b], lines(node, 3, 2)
    assert_include paint(node, 3, 2).diff(nil), "\e[0;1;31ma  "
    node.focused = true
    assert_include paint(node, 3, 2).diff(nil), "\e[0;7;31ma  "
  end

  test "natural size follows the items" do
    node = list(["ab", "世界", 3])
    assert_equal 4, node.natural_width(20)
    assert_equal 3, node.natural_height(20)
  end

  test "arrows move and stop at the ends" do
    assert_true press(:up)
    assert_equal 0, @state.selected
    press(:down)
    press(:down)
    assert_equal 2, @state.selected
    press(:end)
    press(:down)
    assert_equal 5, @state.selected
    press(:home)
    assert_equal 0, @state.selected
  end

  test "page keys move by the drawn height" do
    paint(list(%w[a b c d e f]), 5, 3)
    press(:page_down)
    assert_equal 3, @state.selected
    press(:page_up)
    assert_equal 0, @state.selected
  end

  test "scrolls to keep the selection visible" do
    @state.selected = 3
    assert_equal %w[c d], lines(list(%w[a b c d e]), 3, 2)
  end

  test "clamps the index when items shrink" do
    @state.selected = 9
    list(%w[a b])
    assert_equal 1, @state.selected
  end

  test "empty lists are safe" do
    @state.selected = 4
    assert_nothing_raised { paint(list([]), 3, 2) }
    %i[up down home end page_up page_down enter].each { |key| assert_true press(key, []) }
    assert_empty @chosen
    assert_operator @state.selected, :>=, 0
  end

  test "enter passes item and index and is only consumed with a block" do
    @state.selected = 1
    assert_true press(:enter, %w[a b])
    assert_equal [["b", 1]], @chosen
    assert_false list(%w[a], on_enter: nil).handle(:enter)
  end

  test "leaves other keys alone" do
    assert_false press("q")
    assert_false press(:tab)
  end
end
