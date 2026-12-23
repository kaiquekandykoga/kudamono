# frozen_string_literal: true

require_relative "node"

module Kudamono
  module Widgets
    # Base of the widgets that hold others: the children and the frame around them.
    class Layout < Node
      # Corners (top left, top right, bottom left, bottom right), then the two lines.
      BORDERS = {
        single: "┌┐└┘─│", round: "╭╮╰╯─│", double: "╔╗╚╝═║", thick: "┏┓┗┛━┃"
      }.freeze

      attr_reader :children
      # Set for a named layout, which can have focus like any widget with a key.
      attr_accessor :key, :focused
      # By key, as `on` has them: what to call with the key or the pasted text.
      attr_writer :keys

      attr_reader :descriptions

      def initialize(gap: 0, border: nil, title: nil, padding: 0, help: nil, **options)
        super(**options)
        @descriptions = described(help)
        @gap = spacing(:gap, gap)
        border ||= :single if title
        text = Width.clean(title || "").tr("\n", " ")
        @title = text unless Width.of(text.gsub(/[[:space:]]/, "")).zero?
        @border = border && BORDERS.fetch(border) { raise ArgumentError, "unknown border #{border.inspect}" }.chars
        @inset = spacing(:padding, padding) + (@border ? 1 : 0)
        @children = []
      end

      def <<(child)
        @children << child
        self
      end

      # Whether it has a place to be kept from one build to the next.
      def remembers_position? = false

      def takes?(key) = !!@keys&.[](key)

      def handle(key)
        return false unless @keys

        name, argument = key.is_a?(Keys::Paste) ? [:paste, key.text] : [key, key]
        action = @keys[name] or return false
        action.call(argument)
        true
      end

      def click_on(child)
        action = @keys && @keys[:click] or return false
        action.call(child && index_of(child))
        true
      end

      def drags? = !!@keys&.[](:drag)

      # The pointer's column and row, counted from the top left cell of the layout.
      def dragged(x, y) = @keys[:drag].call(x, y)

      # A child's place, among all of a counted list; and the child at one.
      def index_of(child) = children.index(child)

      def child_at(index) = children[index]

      def path_to(node)
        return super if equal?(node)

        children.each do |child|
          path = child.path_to(node)
          return path.unshift(self) if path
        end
        nil
      end

      def each(&block)
        yield self
        children.each { |child| child.each(&block) }
      end

      # A named layout comes before what is inside it.
      def focusables
        return [] if hidden?

        key ? [self, *shown_focusables] : shown_focusables
      end

      private

      # `help:` names keys as `keys:` does.
      def described(help)
        return {} if help.nil?
        raise ArgumentError, "help needs a hash, not #{help.inspect}" unless help.is_a?(Hash)

        help.each_with_object({}) do |(names, text), table|
          keys = []
          Context.each_of(names, "help") { |name| keys << Context.binding_key(name) }
          Help.describe(table, keys, text)
        end
      end

      def shown_focusables = children.flat_map(&:focusables)

      # Cells of gap or padding; none given is none.
      def spacing(name, size) = size ? cells(name, size) : 0

      def frame = @inset * 2

      # What a child adds to the natural width: none if it is hidden with a height of 0.
      def shown_width(child, max) = child.height == 0 ? 0 : child.natural_width(max)

      # And to the natural height: none if it is hidden with a width of 0.
      def shown_height(child, width) = child.width == 0 ? 0 : child.natural_height(width)

      # A child that grows, unless it is hidden or has its own size (`own`).
      def weight(child, own) = child.public_send(own) || child.hidden? ? 0 : child.grow

      # A child's own size limits it, but never takes it out of its cell.
      def within(own, cell) = own ? [own, cell].min : cell

      # The children that take part along the axis `own`, :height or :width: all but
      # the hidden ones that have no size of their own there to keep as a spacer.
      def placed(own) = children.reject { |child| left_out?(child, own) }

      def left_out?(child, own) = child.hidden? && !child.public_send(own)&.positive?

      def gaps(parts) = between(parts.size, @gap)

      # The gaps between `count` things. Not multiplied for one, as an endless gap times
      # none is no number.
      def between(count, gap) = count > 1 ? gap * (count - 1) : 0

      # Cuts each size to what is left of `total` after the ones before it, keeping room
      # for the later ones marked in `fixed`.
      def limit(sizes, total, gap, fixed)
        later = reserved(sizes, total, gap, fixed)
        used = 0
        sizes.each_with_index.map do |size, index|
          room = total - used - (fixed[index] ? 0 : later[index])
          size = size.clamp(0, [room, 0].max)
          used += size + gap
          size
        end
      end

      # The room to leave after each position for the fixed sizes there, gaps
      # included: none if they cannot all fit anyway.
      def reserved(sizes, total, gap, fixed)
        kept = sizes.zip(fixed).filter_map { |size, is_fixed| size if is_fixed }
        # Even a child squeezed to nothing has its gaps, if there is room for them all.
        return reserved_with_all_gaps(sizes, gap, fixed) if kept.sum + between(sizes.size, gap) <= total

        needed = kept.sum + between(kept.size, gap)
        return Array.new(sizes.size, 0) unless needed.finite? && needed <= total && (kept.empty? || gap.finite?)

        after = 0
        sizes.zip(fixed).reverse.map do |size, is_fixed|
          here = after
          after += size + gap if is_fixed
          here
        end.reverse
      end

      def reserved_with_all_gaps(sizes, gap, fixed)
        after = 0
        seen = false
        (sizes.size - 1).downto(0).map do |index|
          here = seen ? after + between(sizes.size - index, gap) : 0
          if fixed[index]
            after += sizes[index]
            seen = true
          end
          here
        end.reverse
      end

      # Sizes along the main axis: fixed or natural first, then the leftover
      # goes to the growing children in proportion to their weights.
      def share(total, fixed)
        parts = placed(fixed)
        growing = parts.map { |child| weight(child, fixed) }
        sizes = parts.zip(growing).map do |child, weight|
          child.public_send(fixed) || (weight.positive? ? 0 : yield(child))
        end
        distribute(sizes, growing, total - gaps(parts))
      end

      # Weights as exact numbers, so that float ones never lose a cell. Endless
      # ones leave nothing for the others.
      def exact(weights)
        endless = weights.map { |weight| weight.positive? && !weight.finite? ? 1 : 0 }
        return endless if endless.sum.positive?

        # rationalize turns 0.1 into 1/10, but BigDecimal has only to_r.
        weights.map do |weight|
          next 0 unless weight.positive?

          weight.respond_to?(:rationalize) ? weight.rationalize : weight.to_r
        end
      end

      # The size at which each growing child's share holds all of its content, or
      # what the children take side by side if that is more.
      def shared_size(naturals, own)
        weights = exact(placed(own).map { |child| weight(child, own) })
        sum = weights.sum
        growing, rigid = naturals.zip(weights).partition { |_, weight| weight.positive? }
        needed = growing.map { |natural, weight| natural.finite? ? (natural * sum / weight).ceil : natural }
        [rigid.sum(&:first) + (needed.max || 0), naturals.sum].max
      end

      # Adds what is left of `total` to the sizes in proportion to their weights.
      def distribute(sizes, weights, total)
        weights = exact(weights)
        sum = weights.sum
        leftover = total - sizes.sum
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

      def content_width(max)
        width = inner_width([max - frame, 0].max) + frame
        @title ? [width, Width.of(@title) + 4].max : width
      end

      def content_height(width) = inner_height([width - frame, 0].max) + frame

      def draw(canvas, rect)
        fill(canvas, rect)
        draw_border(canvas, rect) if @border
        inner = Rect.new(rect.x + @inset, rect.y + @inset,
                         [rect.width - frame, 0].max, [rect.height - frame, 0].max)
        # Endless padding puts an empty inside at no number at all.
        return if inner.width.zero? || inner.height.zero?

        canvas.clip(inner) { draw_children(canvas, inner) }
      end

      # A layout's other attributes are for its border and title only.
      def backdrop = (Style.new(bg: style.bg) if style.bg)

      def draw_border(canvas, rect)
        top_left, top_right, bottom_left, bottom_right, across, down = @border
        right = rect.x + rect.width - 1
        bottom = rect.y + rect.height - 1
        line = across * [rect.width - 2, 0].max
        canvas.write(rect.x, rect.y, "#{top_left}#{line}#{top_right}", style)
        visible_rows(canvas, rect.y + 1, bottom).each do |row|
          canvas.write(rect.x, row, down, style)
          canvas.write(right, row, down, style)
        end
        canvas.write(rect.x, bottom, "#{bottom_left}#{line}#{bottom_right}", style) if bottom > rect.y
        draw_title(canvas, rect)
      end

      def draw_title(canvas, rect)
        return unless @title && rect.width > 4

        text = cut_title(rect.width - 4)
        canvas.write(rect.x + 1, rect.y, " #{text} ", style) unless Width.of(text).zero?
      end

      # A title that is cut after a space would leave a hole before the border.
      def cut_title(columns)
        text = Width.truncate(@title, columns)
        text == @title ? text : text.sub(/(?<![[:space:]])[[:space:]]+\z/, "")
      end
    end
  end
end
