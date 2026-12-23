# frozen_string_literal: true

require_relative "layout"

module Kudamono
  module Widgets
    # Children in cells, filled left to right and then top to bottom. A track
    # (a column or a row) is a size in cells, :auto or :grow.
    class Grid < Layout
      def initialize(columns:, rows: [], gap: 0, column_gap: nil, row_gap: nil, **options)
        super(gap: gap, **options)
        @columns = tracks(:columns, columns)
        raise ArgumentError, "invalid columns #{columns.inspect}" if @columns.empty?

        @rows = tracks(:rows, rows.nil? ? [] : rows)
        @column_gap = spacing(:column_gap, column_gap || gap)
        @row_gap = spacing(:row_gap, row_gap || gap)
      end

      private

      def tracks(name, spec)
        return Array.new(spec, :grow) if size?(spec)
        raise ArgumentError, "invalid #{name} #{spec.inspect}" unless spec.is_a?(Array)

        spec.each do |track|
          next if size?(track) || track == :auto || track == :grow

          raise ArgumentError, "invalid #{name} track #{track.inspect}"
        end
      end

      def size?(value) = value.is_a?(Integer) && value.positive?

      def row_kinds
        needed = children.size.fdiv(@columns.size).ceil
        @rows + Array.new([needed - @rows.size, 0].max, :auto)
      end

      def inner_width(max) = spread(natural_tracks(@columns, column_naturals(max)), @column_gap)

      def inner_height(width)
        widths = column_widths(width)
        spread(natural_tracks(row_kinds, row_naturals(widths)), @row_gap)
      end

      def spread(sizes, gap) = sizes.sum + between(sizes.size, gap)

      def column_naturals(max)
        column_cells.map { |cells| cells.map { |child| shown_width(child, max) }.max || 0 }
      end

      def column_cells
        Array.new(@columns.size) { |column| children.drop(column).each_slice(@columns.size).map(&:first) }
      end

      def row_cells = Array.new(row_kinds.size) { |row| children[row * @columns.size, @columns.size] || [] }

      def column_widths(total)
        limit_tracks(@columns, column_naturals(total), total, @column_gap) do |sizes|
          kept(@columns, column_cells, sizes, :width, :min_width)
        end
      end

      def row_heights(widths, total)
        limit_tracks(row_kinds, row_naturals(widths), total, @row_gap) do |sizes|
          kept(row_kinds, row_cells, sizes, :height, :min_height)
        end
      end

      def limit_tracks(kinds, naturals, total, gap)
        sizes = sizes(kinds, naturals, total, gap)
        # What tracks keep matters only when they don't all fit, and is slow to find.
        keep = spread(sizes, gap) > total ? yield(sizes) : []
        limit(sizes, total, gap, kinds.map { |kind| size?(kind) }, keep)
      end

      # What each :auto track keeps when space is short: the largest size that a cell
      # in it has of its own, or else as its minimum; nil for none.
      def kept(kinds, cells, sizes, size, minimum)
        kinds.each_with_index.map do |kind, index|
          next unless kind == :auto

          own = cells[index].reject(&:hidden?).filter_map { |child| child.public_send(size) || child.public_send(minimum) }
          [own.max, sizes[index]].min unless own.empty?
        end
      end

      def row_naturals(widths)
        Array.new(row_kinds.size) do |row|
          cells = children[row * widths.size, widths.size] || []
          cells.zip(widths).map { |child, width| cell_height(child, child.width_in(width)) }.max || 0
        end
      end

      # A cell with no width is not drawn, so it takes no rows either.
      def cell_height(child, width) = width.positive? ? child.natural_height(width) : 0

      # Track sizes with nothing cut off: every growing track is as large as the largest.
      def natural_tracks(kinds, naturals)
        largest = kinds.zip(naturals).filter_map { |kind, size| size if kind == :grow }.max
        track_sizes(kinds, naturals, growing: largest)
      end

      # Track sizes when laid out in `total` cells.
      def sizes(kinds, naturals, total, gap)
        weights = kinds.map { |kind| kind == :grow ? 1 : 0 }
        bases = track_sizes(kinds, naturals, growing: 0)
        distribute(bases, weights, total - between(kinds.size, gap))
      end

      def track_sizes(kinds, naturals, growing:)
        kinds.zip(naturals).map { |kind, natural| { grow: growing, auto: natural }.fetch(kind, kind) }
      end

      def draw_children(canvas, rect)
        widths = column_widths(rect.width)
        heights = row_heights(widths, rect.height)
        tops = offsets(rect.y, heights, @row_gap)
        lefts = offsets(rect.x, widths, @column_gap)
        children.each_with_index do |child, index|
          row, column = index.divmod(widths.size)
          child.render(canvas, Rect.new(lefts[column], tops[row],
                                        child.width_in(widths[column]), child.height_in(heights[row])))
        end
      end

      def offsets(start, sizes, gap)
        sizes.map do |size|
          offset = start
          start += size + gap
          offset
        end
      end
    end
  end
end
