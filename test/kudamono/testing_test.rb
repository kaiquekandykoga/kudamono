# frozen_string_literal: true

require "app_helper"

class TestingTest < AppTestCase
  Clock = Kudamono.app do
    state ticks: 0, fast: 0
    every(1) { state.ticks += 1 }
    every(0.1) { state.fast += 1 }
    on("q") { quit }
    view { text "ticks #{state.ticks}" }
  end

  test "advance fires timers as time passes" do
    screen = start(Clock)
    screen.advance(0.5)
    assert_equal [0, 5], [screen.state.ticks, screen.state.fast]
    screen.advance(0.5)
    screen.advance(2)
    assert_equal [3, 30], [screen.state.ticks, screen.state.fast]
    assert_equal "ticks 3", screen.to_s.rstrip
  end

  test "advance stops after quit" do
    screen = start(Clock)
    screen.press("q")
    screen.advance(5)
    assert_equal 0, screen.state.ticks
  end

  test "resize redraws at the new size" do
    screen = start(width: 10, height: 1) { view { text "aaaa bbbb" } }
    screen.resize(4, 2)
    assert_equal "aaaa\nbbbb", screen.to_s
  end

  test "type goes through the key parser" do
    screen = start do
      state keys: []
      on { |key| state.keys << key }
      view { text "" }
    end
    screen.type("é \n\t")
    assert_equal ["é", " ", :ctrl_j, :tab], screen.state.keys
  end

  test "page keys use the drawn height" do
    screen = start(height: 3) do
      state at: 0
      view { list :at, (1..10).to_a, grow: 1 }
    end
    screen.press(:page_down)
    assert_equal 3, screen.state.at
  end
end
