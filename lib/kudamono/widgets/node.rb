# frozen_string_literal: true

require_relative "../canvas"

module Kudamono
  module Widgets
    # Base of every widget: sizing options, style and clipping.
    class Node
      attr_reader :width, :height, :min_width, :max_width, :min_height, :max_height, :grow, :style

      def self.refuse(options)
        raise ArgumentError, "unknown option #{options.map(&:inspect).join(", ")}" unless options.empty?
      end

      def initialize(width: nil, height: nil, min_width: nil, max_width: nil, min_height: nil, max_height: nil,
                     grow: 0, **style)
        Node.refuse(style.keys - Style.members)

        # A computed size can come out negative, which would pull siblings backwards.
        @min_width = min_width && cells(:min_width, min_width)
        @max_width = max_width && cells(:max_width, max_width)
        @min_height = min_height && cells(:min_height, min_height)
        @max_height = max_height && cells(:max_height, max_height)
        @width = width && bound_width(cells(:width, width))
        @height = height && bound_height(cells(:height, height))
        @grow = grow ? number(:grow, grow) : 0
        @style = Style.new(**style)
      end

      # A size or a maximum of 0: it is not drawn, and out of reach.
      def hidden? = flat_width? || flat_height?

      def flat_width? = bound_width(width || 1) == 0

      def flat_height? = bound_height(height || 1) == 0

      # A size kept within the minimum and the maximum, of which the minimum wins.
      def bound_width(size) = bound(size, min_width, max_width)

      def bound_height(size) = bound(size, min_height, max_height)

      # The size across a layout: its own or else the cell's, and never beyond the cell.
      def width_in(cell) = [bound_width(width || cell), cell].min

      def height_in(cell) = [bound_height(height || cell), cell].min

      def natural_width(max) = width || bound_width(content_width([bound_width(max), max].min))

      def natural_height(available) = height || bound_height(content_height(available))

      def render(canvas, rect)
        return if rect.width <= 0 || rect.height <= 0
        return if rect.y >= canvas.height || rect.y + rect.height <= 0

        canvas.clip(rect) do
          canvas.mark(self, rect)
          draw(canvas, rect)
        end
      end

      # What tells a widget that can have focus from the others; nil for the rest.
      def key = nil

      # Only a widget that can have focus ever has it.
      def focused = false

      # Takes a key pressed on it or inside it; false lets it go further out.
      def handle(_key) = false

      # Takes a turn of the wheel over it, as the :up or :down that it counts as.
      def wheel(key) = handle(key)

      # Whether `handle` has a use for the key of that name, for `help`.
      def takes?(_key) = false

      # The keys it has a `help:` for, as a table of `Help`.
      def descriptions = {}

      # Whether something in here takes the focus away from `child`.
      def covers?(_child) = false

      # Takes a mouse click on the cell at column `x`, row `y`; false if it does
      # nothing with it.
      def click(_x, _y) = false

      # Takes a drag that started on it, now at column `x`, row `y`; false if it
      # does nothing with it.
      def drag(_x, _y) = false

      # Takes a click that came to it, on `child` or, with nil, on no child of it.
      def click_on(_child) = false

      # The widgets from this one down to `node`; nil if it isn't in here.
      def path_to(node) = ([self] if equal?(node))

      # Depth-first walk over this widget and everything inside it.
      def each(&block) = yield(self)

      # The widgets in here that can have focus now.
      def focusables = []

      private

      def bound(size, least, most)
        size = most if most && size > most
        least && size < least ? least : size
      end

      def number(name, value)
        return value if value.is_a?(Numeric) && value.real?

        raise ArgumentError, "invalid #{name} #{value.inspect}"
      end

      # NaN is not positive either, so it counts as none, like a negative size.
      def cells(name, size)
        return 0 unless number(name, size).positive?

        size.finite? ? size.floor : size
      end

      def content_width(_max) = 0
      def content_height(_width) = 0

      def draw(canvas, rect) = fill(canvas, rect)

      # The style the whole area is painted with, if it has to be. An underline is
      # for the text, not for the space around it, and so is a link.
      def backdrop = (style.with(underline: false, link: nil) if style.bg || style.reverse)

      def fill(canvas, rect)
        look = backdrop or return

        blank = " " * rect.width
        visible_rows(canvas, rect.y, rect.y + rect.height).each { |row| canvas.write(rect.x, row, blank, look) }
      end

      # A scrolled widget can be far higher than the screen, and only that needs painting.
      def visible_rows(canvas, top, bottom) = [top, 0].max...[bottom, canvas.height].min
    end
  end
end
