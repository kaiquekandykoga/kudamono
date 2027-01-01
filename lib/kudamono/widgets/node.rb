# frozen_string_literal: true

require_relative "../canvas"

module Kudamono
  module Widgets
    # Base of every widget: sizing options, style and clipping.
    class Node
      # The minimums and maximums. Most widgets have none, and keeping them aside keeps
      # those small, which counts when a view has hundreds.
      Bounds = Data.define(:min_width, :max_width, :min_height, :max_height)
      private_constant :Bounds

      attr_reader :width, :height, :grow, :style

      def self.refuse(options)
        raise ArgumentError, "unknown option #{options.map(&:inspect).join(", ")}" unless options.empty?
      end

      def initialize(width: nil, height: nil, min_width: nil, max_width: nil, min_height: nil, max_height: nil,
                     grow: 0, **style)
        Node.refuse(style.keys - Style.members) unless style.empty?

        # A computed size can come out negative, which would pull siblings backwards.
        if min_width || max_width || min_height || max_height
          @bounds = Bounds.new(bound_option(:min_width, min_width), bound_option(:max_width, max_width),
                               bound_option(:min_height, min_height), bound_option(:max_height, max_height))
        else
          @bounds = nil
        end
        # false means none, as in `width: wide && 30`, and is stored as nil like it.
        @width = (bound_width(cells(:width, width)) if width)
        @height = (bound_height(cells(:height, height)) if height)
        @grow = grow ? number(:grow, grow) : 0
        # Most widgets have no looks of their own, or only `false` ones such as
        # `reverse: index == selected`, and share the plain style, which is slow to make.
        @style = style.each_value.all?(false) ? Canvas::PLAIN : Style.new(**style)
      end

      # A size or a maximum of 0: it is not drawn, and out of reach.
      # Layouts ask this of every child several times over, so it stays short without bounds.
      def hidden? = width == 0 || height == 0 || (!@bounds.nil? && (flat_width? || flat_height?))

      def flat_width? = @bounds && !width ? bound_width(1) == 0 : width == 0

      def flat_height? = @bounds && !height ? bound_height(1) == 0 : height == 0

      def bounded? = !@bounds.nil?

      def min_width = @bounds&.min_width
      def max_width = @bounds&.max_width
      def min_height = @bounds&.min_height
      def max_height = @bounds&.max_height

      # A size kept within the minimum and the maximum, of which the minimum wins.
      def bound_width(size) = @bounds ? bound(size, @bounds.min_width, @bounds.max_width) : size

      def bound_height(size) = @bounds ? bound(size, @bounds.min_height, @bounds.max_height) : size

      # The size across a layout: its own or else the cell's, and never beyond the cell.
      def width_in(cell) = width || @bounds ? [bound_width(width || cell), cell].min : cell

      def height_in(cell) = height || @bounds ? [bound_height(height || cell), cell].min : cell

      def natural_width(max)
        return width if width
        return content_width(max) unless @bounds

        bound_width(content_width([bound_width(max), max].min))
      end

      def natural_height(available)
        return height if height

        bound_height(content_height(available))
      end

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

      # Where the user is in a text being edited here, to be compared from one draw
      # to the next; nil for what has none.
      def edit_mark = nil

      # Takes a key pressed on it or inside it; false lets it go further out.
      def handle(_key) = false

      # Takes a turn of the wheel over it, as the :up or :down that it counts as.
      def wheel(key) = handle(key)

      # Whether a sequence of keys in its `keys:` goes on after `key`.
      def begins?(_key) = false

      # Whether `keys:` has that very key.
      def bound?(_key) = false

      # Takes a turn of the sideways wheel over it, :left or :right; false if it
      # does nothing with it.
      def pan(_direction) = false

      # Whether `handle` has a use for the key of that name, for `help`.
      def takes?(_key) = false

      # The keys it has a `help:` for, as a table of `Help`.
      def descriptions = {}

      # Whether it is a list that builds only some of its children.
      def counted? = false

      # Whether something in here takes the focus away from `child`.
      def covers?(_child) = false

      # Takes a mouse click on the cell at column `x`, row `y`; false if it does
      # nothing with it.
      def click(_x, _y) = false

      # Takes a drag that started on it, now at column `x`, row `y`; false if it
      # does nothing with it.
      def drag(_x, _y) = false

      # Takes a click that came to it, on `child` or, with nil, on no child of it. `name`
      # is that of the click in `keys:`.
      def click_on(_child, _name = :click) = false

      # Whether the cell is on a bar that takes the clicks, which then are no one else's.
      def bar_at?(_x, _y) = false

      # Take a double and a triple click on the cell; false if they do nothing with it.
      def select_word(_x, _y) = false
      def select_line(_x, _y) = false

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

      # A minimum or maximum, if there is one.
      def bound_option(name, size) = (cells(name, size) if size)

      # NaN is not positive either, so it counts as none, like a negative size.
      def cells(name, size)
        return 0 unless number(name, size).positive?

        size.finite? ? size.floor : size
      end

      def content_width(_max) = 0
      def content_height(_width) = 0

      def draw(canvas, rect) = fill(canvas, rect)

      # The style the whole area is painted with, if it has to be. An underline is
      # for the text, not for the space around it, and so are strike and a link.
      def backdrop = (style.with(underline: false, strike: false, link: nil) if style.bg || style.reverse)

      def fill(canvas, rect)
        look = backdrop or return

        blank = " " * rect.width
        visible_rows(canvas, rect.y, rect.y + rect.height).each { |row| canvas.write(rect.x, row, blank, look) }
      end

      # A scrolled widget can be far higher than the screen, and only that needs painting.
      # A canvas that isn't drawing needs none, which spares the work on them.
      def visible_rows(canvas, top, bottom) = [top, 0].max...(canvas.drawing? ? [bottom, canvas.height].min : 0)
    end
  end
end
