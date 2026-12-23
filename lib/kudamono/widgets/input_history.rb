# frozen_string_literal: true

module Kudamono
  module Widgets
    # The steps to undo and redo in one input, kept in its memory. A step is what
    # the input was before an edit.
    class InputHistory
      LIMIT = 100

      def initialize(memory)
        @memory = memory
      end

      # Edits of one `kind` in a row are one step, except that a word typed after a
      # space starts another. One of no kind is a step of its own.
      def record(step, kind = nil, space: false)
        push(:undo, step) unless kind && @memory[:run] == kind && (space || !@memory[:space])
        @memory.delete(:redo)
        @memory[:run] = kind
        @memory[:space] = space
      end

      # The next edit starts a step, as after a cursor move.
      def interrupt = @memory.delete(:run)

      def back? = !!@memory[:undo]&.any?

      def forward? = !!@memory[:redo]&.any?

      # The step before, keeping `now` to go forward to; nil if there is none.
      def back(now) = travel(:undo, :redo, now)

      def forward(now) = travel(:redo, :undo, now)

      def clear = %i[undo redo run].each { |name| @memory.delete(name) }

      private

      def push(name, step)
        steps = @memory[name] ||= []
        steps << step
        steps.shift if steps.size > LIMIT
      end

      def travel(from, to, now)
        step = @memory[from]&.pop or return
        push(to, now)
        interrupt
        step
      end
    end
  end
end
