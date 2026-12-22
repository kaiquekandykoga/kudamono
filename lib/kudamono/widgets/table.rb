# frozen_string_literal: true

require_relative "node"

module Kudamono
  module Widgets
    # Rows in columns sized to their content.
    class Table < Node
      GAP = 2

      def initialize(rows, header: nil, **options)
        super(**options)
        @header = header && cells(header)
        @rows = rows.map { |row| cells(row) }
        @rows.unshift(@header) if @header
        @widths = (0...(@rows.map(&:size).max || 0)).map do |column|
          @rows.map { |row| Width.of(row[column].to_s) }.max
        end
      end

      private

      def cells(row) = row.to_a.map { |cell| Width.clean(cell).tr("\n", " ") }

      def content_width(max) = [@widths.sum + (GAP * [@widths.size - 1, 0].max), max].min
      def content_height(_width) = @rows.size

      def draw(canvas, rect)
        super
        @rows.first(rect.height).each_with_index do |row, y|
          look = @header && y.zero? ? style.merge(bold: true) : style
          x = rect.x
          row.zip(@widths) do |cell, width|
            canvas.write(x, rect.y + y, cell, look)
            x += width + GAP
          end
        end
      end
    end
  end
end
