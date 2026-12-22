# frozen_string_literal: true

require_relative "error"
require_relative "state"

module Kudamono
  # Calls the `on(change:)` blocks of an app for the state that has changed.
  # Values are compared with copies, so changes made in place count too.
  class Watcher
    # How many times callbacks may change watched state again before giving up.
    ROUNDS = 100

    # The copies taken here are what later values are compared with.
    def initialize(app, callbacks)
      @app = app
      @context = app.kudamono
      @callbacks = callbacks.compact
      @seen = callbacks.to_h { |name, _| [name, copy_of(name)] }
    end

    # Whether a watched state differs from what its block was last told.
    def pending? = @callbacks.each_key.any? { |name| changed?(name) }

    # Calls back until nothing changes any more, or the app quits.
    def run
      (0..ROUNDS).each do |round|
        name = @callbacks.each_key.find { |key| changed?(key) }
        return if !name || @context.quit
        raise Error, "on(change: #{name.inspect}) keeps changing state" if round == ROUNDS

        notify
      end
    end

    private

    def notify
      @callbacks.each do |name, block|
        break if @context.quit
        next unless changed?(name)

        before = @seen[name]
        @seen[name] = copy_of(name)
        @context.run_block(@app, block, @context.state[name], before)
      end
    end

    # `equal?` first: a NaN that stays is not equal to itself. A difference is
    # confirmed with a copy, as a set or hash changed inside keeps stale hashes.
    def changed?(name)
      value = @context.state[name]
      seen = @seen[name]
      !value.equal?(seen) && ((value != seen && State.copy(value) != seen) || default_changed?(value, seen))
    end

    # Hash#== ignores the default. A default proc leaves it nil, on both sides.
    def default_changed?(value, seen)
      return false unless value.is_a?(Hash) && seen.is_a?(Hash)

      default = value.default
      !default.equal?(seen.default) && default != seen.default && State.copy(default) != seen.default
    end

    def copy_of(name) = State.copy(@context.state[name])
  end
end
