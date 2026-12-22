# frozen_string_literal: true

require "test_helper"

class WidgetTestCase < Test::Unit::TestCase
  W = Kudamono::Widgets

  def paint(node, width, height)
    canvas = Kudamono::Canvas.new(width, height)
    node.render(canvas, Kudamono::Rect.new(0, 0, width, height))
    canvas
  end

  def lines(node, width, height) = paint(node, width, height).to_s.split("\n", -1)

  def label(content, **options) = W::Label.new(content, **options)

  def tree(node, *children)
    children.each { |child| node << child }
    node
  end
end
