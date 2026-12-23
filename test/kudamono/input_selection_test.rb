# frozen_string_literal: true

require "test_helper"

class InputSelectionTest < Test::Unit::TestCase
  def setup
    @memory = {}
  end

  def selection = Kudamono::Widgets::InputSelection.new(@memory)

  test "goes from where it was started to the cursor, either way" do
    assert_nil selection.range(3, 5)
    selection.start(2)
    selection.start(4)
    assert_equal 2...4, selection.range(4, 5)
    assert_equal 0...2, selection.range(0, 5)
  end

  test "is nothing when empty or cleared, and never beyond the text" do
    selection.start(4)
    assert_nil selection.range(4, 5)
    assert_equal 1...3, selection.range(1, 3)
    selection.clear
    assert_nil selection.range(1, 5)
  end
end
