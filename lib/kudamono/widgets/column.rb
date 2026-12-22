# frozen_string_literal: true

require_relative "node"

module Kudamono
  module Widgets
    # Children stacked top to bottom.
    class Column < Node
      attr_reader :children

      def initialize(gap: 0, **options)
        super(**options)
        @gap = gap
        @children = []
      end

      def <<(child)
        @children << child
        self
      end

      def each(&block)
        yield self
        children.each { |child| child.each(&block) }
      end

      private

      def gaps = @gap * [children.size - 1, 0].max

      def content_width(max) = children.map { |child| child.natural_width(max) }.max || 0

      def content_height(width)
        children.sum { |child| child.natural_height(child.width || width) } + gaps
      end

      def draw(canvas, rect)
        fill(canvas, rect)
        draw_children(canvas, rect)
      end

      def draw_children(canvas, rect)
        heights = share(rect.height, :height) { |child| child.natural_height(child.width || rect.width) }
        top = rect.y
        children.zip(heights) do |child, height|
          child.render(canvas, Rect.new(rect.x, top, [child.width || rect.width, rect.width].min, height))
          top += height + @gap
        end
      end

      # Sizes along the main axis: fixed or natural first, then the leftover
      # goes to the growing children in proportion to their weights.
      def share(total, fixed)
        growing = children.map { |child| child.public_send(fixed) ? 0 : child.grow }
        sizes = children.zip(growing).map do |child, weight|
          child.public_send(fixed) || (weight.positive? ? 0 : yield(child))
        end
        distribute(sizes, growing, total - sizes.sum - gaps)
      end

      def distribute(sizes, weights, leftover)
        sum = weights.sum
        return sizes unless sum.positive? && leftover.positive?

        seen = given = 0
        sizes.zip(weights).map do |size, weight|
          seen += weight
          upto = (leftover * seen / sum).floor
          extra = upto - given
          given = upto
          size + extra
        end
      end
    end
  end
end
