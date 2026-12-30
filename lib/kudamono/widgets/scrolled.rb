# frozen_string_literal: true

module Kudamono
  module Widgets
    # What a layout that the user scrolls is told by the runtime. Only one that builds
    # some of its children, or follows edits, has anything to do for these.
    module Scrolled
      def sideways? = false

      def build_around(_child, _rows) = nil

      def keep_built(_child, _rows) = nil

      def follow(_key) = nil
    end
  end
end
