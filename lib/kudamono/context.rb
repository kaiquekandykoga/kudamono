# frozen_string_literal: true

require_relative "error"
require_relative "state"

module Kudamono
  # Everything an app instance has to remember. Kept in one object so that
  # the only private name an app can clash with is `kudamono`.
  class Context
    # The identity of a widget the app gave no name; never equal to a name.
    Anonymous = Data.define(:site, :occurrence)

    # `covered` holds the keys that had focus before a layer covered them, newest last.
    attr_reader :state, :blurred, :posts, :covered
    attr_accessor :focus, :quit, :redraw
    # `wake` ends the runtime's wait; it is nil when nothing is running.
    attr_writer :screen, :wake

    def initialize(defaults)
      @state = State.new(defaults)
      @focus = nil
      @blurred = false
      @covered = []
      @quit = false
      @redraw = false
      @posts = Queue.new
      @wake = nil
      @memory = {}
      @used = Set.new
      @containers = []
      @occurrences = Hash.new(0)
    end

    # May be called from any thread and from signal handlers, so it takes no lock.
    def post(block)
      return if @quit

      @posts << block
      # Read once: the runtime may clear it from another thread.
      wake = @wake
      wake&.call
      nil
    end

    def screen = @screen || raise(Error, "the screen size isn't known until the app runs")

    # Focuses the widget with that key; nil removes focus.
    def focus_on(key)
      @focus = key
      @blurred = key.nil?
    end

    def anonymous_key(site) = Anonymous.new(site, @occurrences[site] += 1)

    # Collects the widgets the block adds.
    def build(root)
      @containers = [root]
      @occurrences.clear
      @used.clear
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

    def binding_for(app, key, block)
      on_enter = block && ->(*args) { app.instance_exec(*args, &block) }
      @used << key.to_sym
      { state: state, memory: (@memory[key.to_sym] ||= {}), on_enter: on_enter }
    end

    # Drops what is remembered about inputs the latest build didn't have.
    def forget_unused = @memory.select! { |key, _| @used.include?(key) }
  end
end
