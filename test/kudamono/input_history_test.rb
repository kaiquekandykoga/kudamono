# frozen_string_literal: true

require "test_helper"

class InputHistoryTest < Test::Unit::TestCase
  def setup
    @memory = {}
  end

  def history = Kudamono::Widgets::InputHistory.new(@memory)

  # The steps that undoing gives, newest first.
  def undone(now = :now)
    steps = []
    steps << (now = history.back(now)) while @memory[:undo]&.any?
    steps
  end

  test "each edit of no kind is a step, and there is none before the first" do
    assert_nil history.back(:now)
    assert_nil history.forward(:now)
    history.record(1)
    history.record(2)
    assert_equal [2, 1], undone
  end

  test "edits of one kind in a row are one step, until interrupted or another kind" do
    history.record(1, :delete)
    history.record(2, :delete)
    history.record(3, :backspace)
    history.interrupt
    history.record(4, :backspace)
    assert_equal [4, 3, 1], undone
  end

  test "a word typed after a space starts a step" do
    [[1, false], [2, true], [3, true], [4, false], [5, false]].each do |step, space|
      history.record(step, :type, space: space)
    end
    assert_equal [4, 1], undone
  end

  test "going back and forward, until a new edit drops what was ahead" do
    history.record(1)
    history.record(2)
    assert_equal 2, history.back(3)
    assert_equal 3, history.forward(2)
    assert_nil history.forward(3)
    assert_equal 2, history.back(3)
    history.record(2)
    assert_nil history.forward(4)
  end

  test "an edit after going back or forward starts a step" do
    history.record(1, :delete)
    history.forward(history.back(2))
    history.record(2, :delete)
    assert_equal [2, 1], undone
  end

  test "keeps the latest 100 steps" do
    1.upto(150) { |step| history.record(step) }
    assert_equal 150.downto(51).to_a, undone
  end

  test "says whether there is a step to go back or forward to" do
    assert_equal [false, false], [history.back?, history.forward?]
    history.record(1)
    assert_equal [true, false], [history.back?, history.forward?]
    history.back(2)
    assert_equal [false, true], [history.back?, history.forward?]
  end

  test "clear forgets all" do
    history.record(1)
    history.record(2)
    history.back(3)
    history.clear
    assert_nil history.back(:now)
    assert_nil history.forward(:now)
  end
end
