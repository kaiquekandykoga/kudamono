# frozen_string_literal: true

require "widget_helper"

class TableTest < WidgetTestCase
  test "sizes columns to content with two space gaps and a bold header" do
    table = W::Table.new([["web", 80], ["database", 5432]], header: %w[name port])
    assert_equal ["name      port", "web       80", "database  5432"], lines(table, 20, 3)
    assert_equal 14, table.natural_width(40)
    assert_equal 3, table.natural_height(40)
    assert_include paint(table, 20, 3).diff(nil), "\e[0;1mname"
  end

  test "handles uneven rows, wide text, clipping and no data" do
    table = W::Table.new([["世界", "b"], ["a"]])
    assert_equal ["世界  b", "a"], lines(table, 8, 2)
    assert_equal ["世界", "a"], lines(table, 5, 2)
    assert_equal 0, W::Table.new([]).natural_height(5)
    assert_equal 0, W::Table.new([]).natural_width(5)
  end
end
