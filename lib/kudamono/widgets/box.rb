# frozen_string_literal: true

require_relative "column"

module Kudamono
  module Widgets
    # A column inside a border.
    class Box < Column
      # Corners (top left, top right, bottom left, bottom right), then the two lines.
      BORDERS = {
        single: "┌┐└┘─│", round: "╭╮╰╯─│", double: "╔╗╚╝═║", thick: "┏┓┗┛━┃"
      }.freeze

      def initialize(title: nil, border: :single, padding: 0, **options)
        super(**options)
        @title = title && Width.clean(title).tr("\n", " ")
        @chars = BORDERS.fetch(border) { raise ArgumentError, "unknown border #{border.inspect}" }.chars
        @inset = padding + 1
      end

      private

      def content_width(max)
        inner = super([max - (@inset * 2), 0].max) + (@inset * 2)
        @title ? [inner, Width.of(@title) + 4].max : inner
      end

      def content_height(width) = super([width - (@inset * 2), 0].max) + (@inset * 2)

      def draw(canvas, rect)
        draw_border(canvas, rect)
        inner = Rect.new(rect.x + @inset, rect.y + @inset,
                         [rect.width - (@inset * 2), 0].max, [rect.height - (@inset * 2), 0].max)
        # The box's own style stops at the border, so the column must not fill.
        canvas.clip(inner) { draw_children(canvas, inner) }
      end

      def draw_border(canvas, rect)
        top_left, top_right, bottom_left, bottom_right, across, down = @chars
        right = rect.x + rect.width - 1
        bottom = rect.y + rect.height - 1
        line = across * [rect.width - 2, 0].max
        canvas.write(rect.x, rect.y, "#{top_left}#{line}#{top_right}", style)
        (rect.y + 1...bottom).each do |row|
          canvas.write(rect.x, row, down, style)
          canvas.write(right, row, down, style)
        end
        canvas.write(rect.x, bottom, "#{bottom_left}#{line}#{bottom_right}", style) if bottom > rect.y
        draw_title(canvas, rect)
      end

      def draw_title(canvas, rect)
        return unless @title && rect.width > 4

        canvas.write(rect.x + 1, rect.y, " #{Width.truncate(@title, rect.width - 4)} ", style)
      end
    end
  end
end
