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
    # The focus from before the requests that haven't been settled yet.
    attr_reader :previous_focus
    # `wake` ends the runtime's wait; it is nil when nothing is running.
    attr_writer :screen, :wake

    def initialize(defaults)
      @state = State.new(defaults)
      @focus = nil
      @blurred = false
      @covered = []
      @quit = false
      @ran = false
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

    def finish_run
      @ran = true
    end

    # Undoes the quit that ended an earlier run; one made before the first run holds.
    def restart
      return unless @ran && @quit

      @posts.clear
      @quit = false
    end

    def screen = @screen || raise(Error, "the screen size isn't known until the app runs")

    # Runs an app block with the app as self. A symbol block such as `&:quit`
    # would go to the first argument, so it names a method of the app instead.
    def run_block(app, block, *args)
      return block.call(app) if symbol_block?(block)

      app.instance_exec(*args, &block)
    end

    # Focuses the widget with that key; nil removes focus.
    def focus_on(key)
      @previous_focus ||= @focus
      @focus = key
      @blurred = key.nil?
    end

    def settle_focus
      @previous_focus = nil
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
      on_enter = block && ->(*args) { run_block(app, block, *args) }
      @used << key.to_sym
      { state: state, memory: (@memory[key.to_sym] ||= {}), on_enter: on_enter }
    end

    # Drops what is remembered about inputs the latest build didn't have.
    def forget_unused = @memory.select! { |key, _| @used.include?(key) }

    private

    # What `&:name` makes, unlike any block written out or taken from a method.
    def symbol_block?(block) = block.lambda? && block.source_location.nil? && block.arity == -2
  end
end
