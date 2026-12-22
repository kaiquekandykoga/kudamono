# frozen_string_literal: true

require "widget_helper"

class ProgressTest < WidgetTestCase
  def bar(value) = lines(W::Progress.new(value), 4, 1).first

  test "fills the width in proportion" do
    assert_equal "██░░", bar(0.5)
    assert_equal 7, W::Progress.new(0).natural_width(7)
    assert_equal 1, W::Progress.new(0).natural_height(7)
  end

  test "clamps and treats NaN as zero" do
    assert_equal "████", bar(3)
    assert_equal "████", bar(Float::INFINITY)
    assert_equal "░░░░", bar(-1)
    assert_equal "░░░░", bar(Float::NAN)
    assert_equal "░░░░", bar(nil)
  end
end
