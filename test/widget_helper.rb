# frozen_string_literal: true

require "test_helper"

class WidgetTestCase < Test::Unit::TestCase
  W = Kudamono::Widgets

  # A widget of a given natural size that remembers where it was drawn.
  class Probe < W::Node
    attr_reader :area

    def initialize(natural_width: 0, natural_height: 1, **options)
      super(**options)
      @natural = [natural_width, natural_height]
    end

    private

    def content_width(max) = [@natural.first, max].min
    def content_height(_width) = @natural.last
    def draw(_canvas, rect) = @area = rect
  end

  def probe(**options) = Probe.new(**options)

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
