# frozen_string_literal: true

module Kudamono
  # A screen area in columns and rows.
  Rect = Data.define(:x, :y, :width, :height) do
    def intersect(other)
      left = [x, other.x].max
      top = [y, other.y].max
      right = [x + width, other.x + other.width].min
      bottom = [y + height, other.y + other.height].min
      Rect.new(left, top, [right - left, 0].max, [bottom - top, 0].max)
    end

    def cover?(column, row) = column >= x && column < x + width && row >= y && row < y + height
  end
end
