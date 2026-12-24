# frozen_string_literal: true

require_relative "../canvas"

module Kudamono
  module Widgets
    # Where the focused widget is in the content of a scrolling list, inside the child
    # that starts `top` rows down. Rows are ranges, counted from the top of the content.
    class FocusSpot
      attr_reader :widget

      def initialize(child, widget, top:, width:, height:)
        @child = child
        @widget = widget
        @top = top
        @width = width
        @height = height
      end

      def key = widget.key

      def edit_mark = widget.edit_mark

      def input? = !!edit_mark

      # All the rows of the widget; nil if it isn't seen in the child.
      def rows
        area = canvas.area_of(widget) or return
        (@top + area.y)...(@top + area.y + area.height)
      end

      # The row with the cursor of an input; nil if the input isn't seen in the child.
      def cursor_rows
        return unless canvas.area_of(widget)

        row = @top + canvas.rect_of(widget).y + widget.cursor_row
        row...(row + 1)
      end

      def higher_than?(visible) = !!rows && rows.size > visible

      # Whether the widget, or the cursor of an input, is at least partly among the
      # `visible` rows from `offset` on.
      def in_sight?(offset, visible)
        bottom = @top + @height
        # A child that is all in or all out needs no drawing aside.
        return true if @top >= offset && bottom <= offset + visible
        return false if @top >= offset + visible || bottom <= offset

        wanted = input? ? cursor_rows : rows
        !!wanted && wanted.begin < offset + visible && wanted.end > offset
      end

      private

      # All of the child, drawn aside to find where things are in it. Only the marks are
      # needed, and cells for all of a very high child would take long to make.
      def canvas
        @canvas ||= Canvas.new(@width, @height, marking: true, drawing: false).tap do |canvas|
          @child.render(canvas, Rect.new(0, 0, @child.width_in(@width), @height))
        end
      end
    end
  end
end
