# frozen_string_literal: true

require_relative "grab"

module Kudamono
  # What the mouse reaches at a cell of the view: the widgets from the root down
  # to the one that is seen there.
  class Pointer
    # `canvas` is a marking one that `root` was just drawn on. nil if it shows
    # nothing at the cell, or only what keys don't reach either.
    def self.at(root, canvas, x, y)
      hit = canvas.at(x, y) or return
      path = root.path_to(hit)
      new(path, x, y) unless covered?(path)
    end

    # Whether the end of `path`, from the root down, is under something.
    def self.covered?(path) = path.each_cons(2).any? { |widget, child| widget.covers?(child) }

    def initialize(path, x, y)
      @path = path
      @x = x
      @y = y
    end

    # The innermost of `widgets` that the cell is on.
    def innermost(widgets) = @path.reverse.find { |widget| widgets.include?(widget) }

    # What the drags from a press here go to.
    def grab = Grab.new(@path)

    # The names of what the cell is in, and [name, index] for each child of a named
    # layout on the way to it.
    def hovered
      names = @path.map(&:key).grep(Symbol)
      children = @path.each_cons(2).filter_map do |widget, child|
        [widget.key, widget.index_of(child)] if widget.key.is_a?(Symbol)
      end
      Set[*names, *children]
    end

    # Offers `key`, for a turn of the wheel, to the focused widget and to the
    # layouts under the pointer, focused or not; true if one took it.
    def scroll(key)
      @path.reverse_each.any? { |widget| (widget.focused || widget.is_a?(Widgets::Layout)) && widget.wheel(key) }
    end

    # A turn of the sideways wheel, for the layouts under the pointer only, as
    # trackpads send it by accident; true if one took it.
    def pan(direction) = @path.reverse_each.any? { |widget| widget.pan(direction) }

    # Lets the widget that was clicked react, or else the layouts around it, the
    # innermost first.
    def click
      @path.last.click(@x, @y) || run_keys(:click)
    end

    # What the second and the third press at a cell add to the first.
    def repeated(count)
      case count
      when 2
        @path.last.select_word(@x, @y)
        run_keys(:double_click)
      when 3 then @path.last.select_line(@x, @y)
      end
    end

    # Runs the block for `name` in the `keys:` of the innermost layout that has one.
    def run_keys(name)
      return false if @path.any? { |widget| widget.bar_at?(@x, @y) }

      @path.zip(@path.drop(1)).reverse_each.any? { |widget, child| widget.click_on(child, name) }
    end
  end
end
