# frozen_string_literal: true

require "app_helper"
require_relative "../../examples/counter"
require_relative "../../examples/todo"
require_relative "../../examples/dashboard"

class ExamplesTest < AppTestCase
  test "counter counts up and down and quits" do
    screen = start(Counter, width: 30, height: 6)
    screen.press("+", :up, "+", "-", :down, "+")
    assert_equal 2, screen.state.count
    assert_include screen.to_s, "Counter"
    assert_match(/│ +2 +│/, screen.to_s)
    screen.press("q")
    assert_false screen.running?
  end

  test "todo adds, selects and deletes items, and quits with esc" do
    screen = start(Todo, width: 40, height: 10)
    screen.type("Milk")
    screen.press(:enter)
    assert_equal ["Buy fruit", "Milk"], screen.state.items
    assert_equal "", screen.state.draft
    assert_include screen.to_s, "2 items"
    screen.press(:tab, :down, :ctrl_d)
    assert_equal ["Buy fruit"], screen.state.items
    screen.press(:ctrl_d, :ctrl_d)
    assert_empty screen.state.items
    screen.press(:esc)
    assert_false screen.running?
  end

  test "dashboard updates on a timer" do
    screen = start(Dashboard, width: 60, height: 14)
    before = screen.to_s
    screen.advance(2)
    assert_not_equal before, screen.to_s
    assert_include screen.to_s, "Up 2s"
    %w[CPU Memory Services name █].each { |word| assert_include screen.to_s, word }
    screen.press("q")
    assert_false screen.running?
  end
end
