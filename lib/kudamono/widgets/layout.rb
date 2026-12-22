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

      def initialize(gap: 0, border: nil, title: nil, padding: 0, **options)
        super(**options)
        @gap = spacing(gap)
        border ||= :single if title
        text = Width.clean(title || "").tr("\n", " ")
        @title = text unless Width.of(text).zero?
        @border = border && BORDERS.fetch(border) { raise ArgumentError, "unknown border #{border.inspect}" }.chars
        @inset = spacing(padding) + (@border ? 1 : 0)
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

      def focusables = children.flat_map(&:focusables)

      private

      # Cells of gap or padding; none given is none.
      def spacing(size) = size ? cells(size) : 0

      def frame = @inset * 2

      # A child's own size limits it, but never takes it out of its cell.
      def within(own, cell) = own ? [own, cell].min : cell

      def gaps = @gap * [children.size - 1, 0].max

      # Cuts each size to what is left of `total` after the ones before it.
      def limit(sizes, total, gap)
        used = 0
        sizes.map do |size|
          size = size.clamp(0, [total - used, 0].max)
          used += size + gap
          size
        end
      end

      # Sizes along the main axis: fixed or natural first, then the leftover
      # goes to the growing children in proportion to their weights.
      def share(total, fixed)
        growing = children.map { |child| child.public_send(fixed) ? 0 : child.grow }
        sizes = children.zip(growing).map do |child, weight|
          child.public_send(fixed) || (weight.positive? ? 0 : yield(child))
        end
        distribute(sizes, growing, total - gaps)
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
      # what the children take side by side if that is more. A child with its own
      # size (`own`) does not grow.
      def shared_size(naturals, own)
        weights = exact(children.map { |child| child.public_send(own) ? 0 : child.grow })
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

        text = Width.truncate(@title, rect.width - 4)
        canvas.write(rect.x + 1, rect.y, " #{text} ", style) unless Width.of(text).zero?
      end
    end
  end
end
