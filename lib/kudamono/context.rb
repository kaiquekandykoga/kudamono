# frozen_string_literal: true

require_relative "error"
require_relative "state"

module Kudamono
  # Everything an app instance has to remember. Kept in one object so that
  # the only private name an app can clash with is `kudamono`.
  class Context
    attr_reader :state
    attr_accessor :focus, :blurred, :quit

    def initialize(defaults)
      @state = State.new(defaults)
      @focus = nil
      @blurred = false
      @quit = false
      @memory = {}
      @containers = []
    end

    # Collects the widgets the block adds.
    def build(root)
      @containers = [root]
      yield
      root
    ensure
      @containers = []
    end

    def add(node)
      parent = @containers.last or raise Error, "widgets can only be used inside view"
      parent << node
      node
    end

    def nest(node)
      add(node)
      @containers.push(node)
      begin
        yield if block_given?
      ensure
        @containers.pop
      end
      node
    end

    def binding_for(app, kind, key, block)
      on_enter = block && ->(*args) { app.instance_exec(*args, &block) }
      { state: state, memory: (@memory[[kind, key.to_sym]] ||= {}), on_enter: on_enter }
    end
  end
end
