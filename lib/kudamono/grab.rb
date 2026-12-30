# frozen_string_literal: true

module Kudamono
  # What a press of the mouse took hold of, for its drags. Widgets are rebuilt after
  # every event, so it remembers how to find them again.
  class Grab
    # The name of a widget, if it has one, and the indices of the children down to
    # it from the root.
    Place = Data.define(:layout, :key, :indices)

    # `path` is what was pressed, from the root down.
    def initialize(path)
      # A layout can be it too, as a list is for its scrollbar.
      @widget = place(path, path.size - 1)
      index = path.rindex { |node| node.is_a?(Widgets::Layout) && node.drags? }
      @layout = place(path, index) if index
    end

    # The widget pressed and the layout that takes the drags, as they are under
    # `root`; nil if there is none.
    def widget(root) = find(root, @widget)

    def layout(root) = find(root, @layout)

    private

    def place(path, depth)
      node = path[depth]
      indices = path.take(depth + 1).each_cons(2).map { |parent, child| parent.index_of(child) }
      Place.new(node.is_a?(Widgets::Layout), node.key, indices)
    end

    def find(root, place)
      return unless place

      node = place.indices.reduce(root) { |at, index| at.is_a?(Widgets::Layout) ? at.child_at(index) : break }
      return node if found?(node, place)

      root.enum_for(:each).find { |other| found?(other, place) } if place.key
    end

    def found?(node, place) = !node.nil? && node.is_a?(Widgets::Layout) == place.layout && node.key == place.key
  end
end
