# frozen_string_literal: true

require_relative "layout"

module Kudamono
  module Widgets
    # Children on top of each other, the later ones above.
    class Overlay < Layout
      HORIZONTAL = { left: 0, center: 0.5, right: 1 }.freeze
      VERTICAL = { top: 0, center: 0.5, bottom: 1 }.freeze

      def initialize(align: :center, valign: :center, **options)
        super(**options)
        align = :center if align.nil?
        valign = :center if valign.nil?
        @align = HORIZONTAL.fetch(align) { raise ArgumentError, "unknown align #{align.inspect}" }
        @valign = VERTICAL.fetch(valign) { raise ArgumentError, "unknown valign #{valign.inspect}" }
      end

      def covers?(child)
        top = children.rindex { |layer| !layer.focusables.empty? }
        !top.nil? && children.index(child) < top
      end

      private

      # Only the topmost layer with something to focus: the others are covered.
      def shown_focusables
        children.reverse_each.lazy.map(&:focusables).find { |found| !found.empty? } || []
      end

      def inner_width(max) = children.map { |child| shown_width(child, max) }.max || 0

      def inner_height(width)
        children.each_with_index.map { |child, index| shown_height(child, layer_width(child, index, width)) }.max || 0
      end

      def draw_children(canvas, rect)
        under = canvas.snapshot(rect) if children.size > 1
        children.each_with_index do |child, index|
          area = place(child, index, rect)
          canvas.clear(area, under) if index.positive?
          child.render(canvas, area)
        end
      end

      def place(child, index, rect)
        width = layer_width(child, index, rect.width)
        height = layer_height(child, index, width, rect.height)
        x = rect.x + ((rect.width - width) * @align).floor
        y = rect.y + ((rect.height - height) * @valign).floor
        Rect.new(x, y, width, height)
      end

      def layer_width(child, index, room)
        size = child.width || (fills?(child, index) ? room : child.natural_width(room))
        [child.bound_width(size), room].min
      end

      def layer_height(child, index, width, room)
        size = child.height || (fills?(child, index) ? room : child.natural_height(width))
        [child.bound_height(size), room].min
      end

      # The first layer and the growing ones take the whole inside.
      def fills?(child, index) = index.zero? || child.grow.positive?
    end
  end
end
