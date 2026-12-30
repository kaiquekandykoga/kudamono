# frozen_string_literal: true

require "app_helper"

# The keys of Readline in an input.
class InputReadlineTest < AppTestCase
  APP = Kudamono.app do
    state text: "", log: []
    on(:ctrl_k, :ctrl_b, :ctrl_f, :alt_d) { |key| state.log << key }
    view { input :text }
  end

  private

  def typed(text, *keys)
    ui = start(APP)
    ui.type(text)
    ui.press(*keys)
  end

  # Where a typed "|" lands after the keys.
  def landing(*keys, from: "one two three") = typed(from, *keys, "|").state.text

  public

  test "ctrl_k deletes to the end of the line" do
    assert_equal "one |", landing(*[:left] * 9, :ctrl_k)
    assert_equal "abc|", landing(:ctrl_k, from: "abc")
    assert_equal [], typed("abc", :ctrl_k).state.log
  end

  test "alt_d deletes the word after, like alt_delete" do
    assert_equal "| two three", landing(:home, :alt_d)
  end

  test "ctrl_b and ctrl_f move like left and right, and end a selection like them" do
    assert_equal "a|bc", landing(:ctrl_b, :ctrl_b, from: "abc")
    assert_equal "ab|c", landing(:ctrl_b, :ctrl_b, :ctrl_f, from: "abc")
    assert_equal "a|bcd", landing(:left, :shift_left, :shift_left, :ctrl_b, from: "abcd")
    assert_equal "abc|d", landing(:left, :shift_left, :shift_left, :ctrl_f, from: "abcd")
    assert_equal [], typed("", :ctrl_b, :ctrl_f).state.log
  end

  test "ctrl_k deletes a selection only" do
    assert_equal "a|d", landing(:left, :shift_left, :shift_left, :ctrl_k, from: "abcd")
  end

  test "ctrl_k in a multiline input deletes the line break at the end of a line" do
    ui = start do
      state text: "ab\ncd"
      view { input :text, multiline: true }
    end
    ui.press(:ctrl_home, :right, :ctrl_k)
    assert_equal "a\ncd", ui.state.text
    ui.press(:ctrl_k)
    assert_equal "acd", ui.state.text
  end
end
