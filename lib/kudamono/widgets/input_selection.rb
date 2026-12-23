# frozen_string_literal: true

module Kudamono
  module Widgets
    # The selection of one input, kept in its memory: where it was started, its other
    # end being the cursor.
    class InputSelection
      def initialize(memory)
        @memory = memory
      end

      # Selects from `position`, unless selecting already.
      def start(position) = @memory[:anchor] ||= position

      def clear = @memory.delete(:anchor)

      # The positions selected in a text of `size` with the cursor at `position`; nil
      # if there are none.
      def range(position, size)
        anchor = @memory[:anchor]&.clamp(0, size)
        return if !anchor || anchor == position

        anchor < position ? anchor...position : position...anchor
      end
    end
  end
end
