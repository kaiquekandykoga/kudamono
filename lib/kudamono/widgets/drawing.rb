# frozen_string_literal: true

require_relative "node"

module Kudamono
  module Widgets
    # Cells that the app writes itself. The block runs when the widget is painted, which
    # may be more than once per change, as the mouse also draws the view: it should only
    # draw.
    class Drawing < Node
      # What the block draws on: the widget, with (0, 0) at its top left.
      class Area
        def initialize(canvas, rect, style, theme)
          @canvas = canvas
          @rect = rect
          @style = style
          @theme = theme
        end

        def width = @rect.width
        def height = @rect.height

        def write(x, y, text, **styles)
          look = @style.with(**look_of(styles))
          column = cell(:x, x)
          row = cell(:y, y)
          # The canvas clips what starts to the left; the rest is checked first, as
          # numbers can be too large for it.
          return unless column && row && row >= 0 && row < height && column < width

          @canvas.write(@rect.x + column, @rect.y + row, text, look)
          nil
        end

        private

        # The one place where the style hash of a write turns into styles.
        def look_of(styles)
          unknown = styles.keys - Style.members
          raise ArgumentError, "unknown style #{unknown.map(&:inspect).join(", ")}" unless unknown.empty?

          Style.overrides(@theme ? @theme.resolve(styles) : styles)
        end

        # nil for NaN and the infinite, which are nowhere.
        def cell(name, position)
          raise ArgumentError, "invalid #{name} #{position.inspect}" unless position.is_a?(Numeric) && position.real?

          position.floor if position.finite?
        end
      end

      def initialize(on_draw, theme: nil, **options)
        super(**options)
        raise ArgumentError, "draw needs a block" unless on_draw

        @on_draw = on_draw
        @theme = theme
      end

      private

      def draw(canvas, rect)
        return unless canvas.shows?(rect)

        super
        @on_draw.call(Area.new(canvas, rect, style, @theme))
      end
    end
  end
end
