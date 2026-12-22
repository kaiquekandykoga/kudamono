# frozen_string_literal: true

require "app_helper"

class TestingTest < AppTestCase
  Clock = Kudamono.app do
    state ticks: 0, fast: 0
    every(1) { state.ticks += 1 }
    every(0.1) { state.fast += 1 }
    on("q") { quit }
    view { label "ticks #{state.ticks}" }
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
    screen = start(width: 10, height: 1) { view { label "aaaa bbbb" } }
    screen.resize(4, 2)
    assert_equal "aaaa\nbbbb", screen.to_s
  end

  test "type goes through the key parser" do
    screen = start do
      state keys: []
      on { |key| state.keys << key }
      view { label "" }
    end
    screen.type("é \n\t")
    assert_equal ["é", " ", :enter, :tab], screen.state.keys
  end

  test "resize runs the view again with the new screen size" do
    ui = start(width: 10, height: 1) { view { label "#{screen.width}x#{screen.height}" } }
    ui.resize(20, 3)
    assert_equal "20x3", ui.to_s.rstrip
  end

  test "resizing to the same size does not run the view" do
    ui = start(width: 10, height: 1) do
      state runs: 0
      view { label state.runs += 1 }
    end
    ui.resize(10, 1)
    assert_equal 1, ui.state.runs
  end

  test "focus and an input's cursor survive a resize" do
    ui = start(width: 10, height: 2) do
      state a: "", b: ""
      view do
        input :a
        input :b
      end
    end
    ui.press(:tab, "x", "z", :left)
    ui.resize(20, 4)
    ui.press("y")
    assert_equal ["", "xyz"], [ui.state.a, ui.state.b]
  end

  test "redraw has no visible effect" do
    ui = start(width: 10, height: 1) do
      on(:ctrl_l) { redraw }
      view { label "x" }
    end
    ui.press(:ctrl_l)
    assert_equal "x", ui.to_s.rstrip
  end
end
