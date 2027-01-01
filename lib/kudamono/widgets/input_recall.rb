# frozen_string_literal: true

module Kudamono
  module Widgets
    # What was submitted in one input, for up and down to bring back. Where they are
    # in it is kept in the input's memory.
    class InputRecall
      LIMIT = 1000

      # `source` is true for a list of the input's own, an Array for the app's, oldest
      # first, and nil or false for none.
      def initialize(memory, source)
        @memory = memory
        @entries = entries_of(source)
        @limit = (LIMIT if source == true)
      end

      # The block says whether the newest entry is the same as `value`.
      def add(value)
        return if !@entries || value.empty? || (!@entries.empty? && yield(@entries.last))

        @entries << value
        @entries.shift if @limit && @entries.size > @limit
      end

      def older? = !!@entries && index.positive?

      def newer? = !!@entries && !!@memory[:recall]

      # The one before; `draft` is kept for coming back to.
      def older(draft)
        step = index - 1
        @memory[:recall] ||= { draft: draft.dup }
        @memory[:recall][:index] = step
        @entries[step]
      end

      # The one after, or the draft after the newest, which ends the recall.
      def newer
        step = index + 1
        return stop[:draft] if step >= @entries.size

        @memory[:recall][:index] = step
        @entries[step]
      end

      # Ends the recall, giving what it kept.
      def stop = @memory.delete(:recall)

      private

      # Past the newest when not recalling. The app may have shortened its list.
      def index = [@memory[:recall]&.fetch(:index) || @entries.size, @entries.size].min

      def entries_of(source)
        case source
        when nil, false then nil
        when true then @memory[:submitted] ||= []
        when Array then source
        else raise ArgumentError, "history needs true or an Array, not #{source.inspect}"
        end
      end
    end
  end
end
