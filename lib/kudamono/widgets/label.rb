# frozen_string_literal: true

require_relative "node"

module Kudamono
  module Widgets
    # A block of text, wrapped and aligned.
    class Label < Node
      ALIGNMENTS = { left: 0, center: 0.5, right: 1 }.freeze

      def initialize(content, align: :left, wrap: true, **options)
        super(**options)
        @content = Width.clean(content)
        @align = ALIGNMENTS.fetch(align) { raise ArgumentError, "unknown align #{align.inspect}" }
        @wrap = wrap
      end

      private

      def content_width(max) = [lines.map { |line| Width.of(line) }.max || 0, max].min
      def content_height(width) = lines(width).size

      def lines(width = nil)
        return Width.wrap(@content, width) if width && @wrap

        @content.empty? ? [""] : @content.split("\n", -1)
      end

      def draw(canvas, rect)
        super
        lines(rect.width).each_with_index do |line, row|
          line = Width.truncate(line, rect.width)
          indent = ((rect.width - Width.of(line)) * @align).floor
          canvas.write(rect.x + indent, rect.y + row, line, style)
        end
      end
    end
  end
end
