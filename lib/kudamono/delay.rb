# frozen_string_literal: true

module Kudamono
  # A block waiting to run once, as `after` returns it: `cancel` drops it.
  class Delay
    # nil until a run starts counting.
    attr_reader :due, :block

    # `pending` is the list it waits in, and leaves when it is run or cancelled.
    def initialize(pending, seconds, block)
      @pending = pending
      @seconds = seconds
      @block = block
      @due = nil
    end

    def start(now) = @due ||= now + @seconds

    def cancel
      @pending.delete(self)
      nil
    end
  end
end
