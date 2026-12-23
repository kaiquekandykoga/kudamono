# frozen_string_literal: true

module Kudamono
  # What the mouse reaches at a cell of the view: the widgets from the root down
  # to the one that is seen there.
  class Pointer
    # `canvas` is a marking one that `root` was just drawn on. nil if it shows
    # nothing at the cell, or only what keys don't reach either.
    def self.at(root, canvas, x, y)
      hit = canvas.at(x, y) or return
      path = root.path_to(hit)
      new(path, x, y) unless path.each_cons(2).any? { |widget, child| widget.covers?(child) }
    end

    def initialize(path, x, y)
      @path = path
      @x = x
      @y = y
    end

    # The innermost of `widgets` that the cell is on.
    def innermost(widgets) = @path.reverse.find { |widget| widgets.include?(widget) }

    # Offers `key`, for a turn of the wheel, to the focused widget and to the
    # layouts under the pointer, focused or not; true if one took it.
    def scroll(key)
      @path.reverse_each.any? { |widget| (widget.focused || widget.is_a?(Widgets::Layout)) && widget.handle(key) }
    end

    # Lets the widget that was clicked react, or else the layouts around it, the
    # innermost first.
    def click
      @path.last.click(@x, @y) || @path.zip(@path.drop(1)).reverse_each.any? do |widget, child|
        widget.click_on(child)
      end
    end
  end
end
