# frozen_string_literal: true

require_relative "../canvas"

module Kudamono
  module Widgets
    # The bar of a list as it was last drawn: `length` cells down from column `x`, row
    # `y`, for `visible` rows of `total`, with `above` of them over the area.
    Scrollbar = Data.define(:x, :y, :length, :above, :visible, :total) do
      # At least a cell, and two short of the track, so that the thumb can be at neither end.
      def size = divide(length * visible, total).clamp(1, [length - 2, 1].max)

      # The cell of the track where the thumb starts: the first only at the top of the
      # content and the last only at its bottom.
      def start
        return 0 if above <= 0
        return room if above >= scrollable

        divide(room * above, scrollable).clamp([1, room - 1].min, [room - 1, 0].max)
      end

      # The rows over the area with the thumb starting at that cell.
      def above_at(cell)
        return 0 if cell <= 0
        return scrollable if cell >= room

        divide(cell * scrollable, room)
      end

      def cover?(column, row) = column == x && row >= y && row < y + length

      def draw(canvas, style, thumb:, track:)
        first = start
        cells = first...(first + size)
        (0...length).each do |cell|
          next canvas.write(x, y + cell, thumb, style) if cells.cover?(cell)

          canvas.write(x, y + cell, "│", style.merge(dim: true)) if track
        end
      end

      private

      def room = length - size

      def scrollable = total - visible

      def divide(one, other) = (one + (other / 2)) / other
    end
  end
end
