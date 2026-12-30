# frozen_string_literal: true

require "app_helper"

# Putting back with Ctrl+Y what a delete removed.
class InputYankTest < AppTestCase
  APP = Kudamono.app do
    state one: "", two: "", secret: "", log: []
    on(:ctrl_y) { |key| state.log << key }
    view do
      input :one
      input :two
      input :secret, mask: true
    end
  end

  private

  def typed(text, *keys)
    ui = start(APP)
    ui.type(text)
    ui.press(*keys)
  end

  public

  test "ctrl_u then ctrl_y puts the text back" do
    assert_equal "ab cd", typed("ab cd", :ctrl_u, :ctrl_y).state.one
  end

  test "every deleting key that removes a word or a line can be yanked" do
    { ctrl_w: "cd", alt_backspace: "cd", ctrl_backspace: "cd", ctrl_u: "ab cd" }.each do |key, removed|
      assert_equal removed, typed("ab cd", key, :tab, :ctrl_y).state.two, key.to_s
    end
    { ctrl_k: "ab cd", alt_d: "ab", alt_delete: "ab", ctrl_delete: "ab" }.each do |key, removed|
      assert_equal removed, typed("ab cd", :home, key, :tab, :ctrl_y).state.two, key.to_s
    end
  end

  test "only the latest kill is kept" do
    assert_equal "ab ", typed("ab cd", :ctrl_w, :ctrl_w, :ctrl_y).state.one
  end

  test "backspace, delete, a selection and a key that removes nothing leave the kill alone" do
    assert_equal "ab", typed("ab", :ctrl_u, "xy", :backspace, :home, :delete, :tab, :ctrl_y).state.two
    assert_equal "ab", typed("ab", :ctrl_u, "xy", :shift_left, :ctrl_w, :tab, :ctrl_y).state.two
    assert_equal "ab", typed("ab", :ctrl_u, :ctrl_u, :ctrl_k, :ctrl_w, :tab, :ctrl_y).state.two
  end

  test "a masked input gives nothing to yank, but takes a yank" do
    ui = typed("ab", :ctrl_u, :tab, :tab, "s", :ctrl_u, :shift_tab, :ctrl_y)
    assert_equal "ab", ui.state.two
    assert_equal "ab", ui.press(:tab, :ctrl_y).state.secret
  end

  test "a yank is one step to undo, and replaces a selection" do
    ui = typed("ab cd", :ctrl_u, "xy", :ctrl_y)
    assert_equal "xyab cd", ui.state.one
    assert_equal "xy", ui.press(:ctrl_underscore).state.one
    assert_equal "xyab cd", ui.press("z", :shift_left, :ctrl_y).state.one
  end

  test "ctrl_y redoes before it yanks" do
    ui = typed("ab", :ctrl_u, :ctrl_underscore, :ctrl_underscore, :ctrl_y)
    assert_equal "ab", ui.state.one
    assert_equal "", ui.press(:ctrl_y).state.one
    assert_equal "ab", ui.press(:ctrl_y).state.one
  end

  test "ctrl_y goes to the bindings with nothing to redo or yank" do
    ui = typed("", :ctrl_y)
    assert_equal [:ctrl_y], ui.state.log
    assert_equal [:ctrl_y], ui.press("a", :ctrl_u, :ctrl_y).state.log
  end

  test "line breaks are yanked into one line as spaces" do
    ui = start do
      state body: "a\nb", line: ""
      view do
        input :body, multiline: true
        input :line
      end
    end
    ui.press(:ctrl_home, :right, :ctrl_k, :tab, :ctrl_y)
    assert_equal " ", ui.state.line
    ui.press(:shift_tab, :ctrl_y)
    assert_equal "a\nb", ui.state.body
  end
end
