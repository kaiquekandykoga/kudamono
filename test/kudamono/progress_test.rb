# frozen_string_literal: true

require "app_helper"

class ProgressTest < AppTestCase
  def app_of(value)
    start do
      on("p") { progress value }
      view { label "x" }
    end.press("p")
  end

  test "progress is a number kept from 0 to 1, true or none" do
    { 0.5 => 0.5, 2 => 1, -1 => 0, Float::INFINITY => 1, true => true, nil => nil, false => nil }.each do |given, kept|
      assert_equal [kept], [app_of(given).progress], given.inspect
    end
  end

  test "anything else is refused, NaN too" do
    ["1", :half, Float::NAN, Complex(1, 1)].each do |value|
      assert_raise(ArgumentError, value.inspect) { app_of(value) }
    end
  end

  test "it holds until changed, and the view may call it" do
    ui = start do
      state done: 0
      on("+") { state.done += 1 }
      view do
        progress state.done / 4.0
        label "x"
      end
    end
    assert_equal 0, ui.progress
    assert_equal 0.25, ui.press("+").progress
  end
end
