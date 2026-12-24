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

      def inner_width(max)
        spread(natural_tracks(@columns, column_naturals(max)), @column_gap, collapsed(@columns, column_cells))
      end

      def inner_height(width)
        widths = column_widths(width)
        spread(natural_tracks(row_kinds, row_naturals(widths)), @row_gap, collapsed(row_kinds, row_cells))
      end

      def spread(sizes, gap, gone = []) = sizes.sum + between(sizes.size - gone.count(true), gap)

      # Which tracks take no space and no gap: the automatic ones whose cells are all hidden.
      def collapsed(kinds, cells)
        kinds.zip(cells).map { |kind, inside| kind == :auto && !inside.empty? && inside.all?(&:hidden?) }
      end

      def column_naturals(max)
        column_cells.map { |cells| cells.map { |child| shown_width(child, max) }.max || 0 }
      end

      def column_cells
        Array.new(@columns.size) { |column| children.drop(column).each_slice(@columns.size).map(&:first) }
      end

      def row_cells = Array.new(row_kinds.size) { |row| children[row * @columns.size, @columns.size] || [] }

      def column_widths(total)
        limit_tracks(@columns, column_cells, column_naturals(total), total, @column_gap, :width, :min_width)
      end

      def row_heights(widths, total)
        limit_tracks(row_kinds, row_cells, row_naturals(widths), total, @row_gap, :height, :min_height)
      end

      # The size of each track in `total` cells, `size` and `minimum` naming the side of
      # a cell that they are measured along. Collapsed ones are left out of the sharing.
      def limit_tracks(kinds, cells, naturals, total, gap, size, minimum)
        gone = collapsed(kinds, cells)
        kinds, cells, naturals = [kinds, cells, naturals].map { |list| list.reject.with_index { |_, i| gone[i] } }
        sizes = sizes(kinds, naturals, total, gap)
        # What tracks keep matters only when they don't all fit, and is slow to find.
        keep = spread(sizes, gap) > total ? kept(kinds, cells, sizes, size, minimum) : []
        sizes = limit(sizes, total, gap, kinds.map { |kind| size?(kind) }, keep)
        gone.map { |collapsed| collapsed ? 0 : sizes.shift }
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
        tops = offsets(rect.y, heights, @row_gap, collapsed(row_kinds, row_cells))
        lefts = offsets(rect.x, widths, @column_gap, collapsed(@columns, column_cells))
        children.each_with_index do |child, index|
          row, column = index.divmod(widths.size)
          child.render(canvas, Rect.new(lefts[column], tops[row],
                                        child.width_in(widths[column]), child.height_in(heights[row])))
        end
      end

      def offsets(start, sizes, gap, gone)
        sizes.zip(gone).map do |size, collapsed|
          offset = start
          start += size + gap unless collapsed
          offset
        end
      end
    end
  end
end
