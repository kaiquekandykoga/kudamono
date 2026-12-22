# frozen_string_literal: true

require_relative "canvas"
require_relative "error"
require_relative "keys"

module Kudamono
  # Drives one app: builds the view, dispatches keys and renders.
  class Runtime
    MONOTONIC = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
    # The longest wait for input, so resizes are noticed.
    IDLE = 0.1
    # Forgives floating point error when comparing times.
    EPSILON = 1e-9
    Schedule = Struct.new(:interval, :block, :due)

    attr_reader :app

    def initialize(app, width: 0, height: 0, clock: nil)
      @app = app
      @context = app.kudamono
      @view = app.class.view or raise Error, "#{app.class} has no view; declare one with `view do ... end`"
      @bindings = app.class.bindings
      @catch_all = app.class.catch_all
      @width = width
      @height = height
      @clock = clock
      @timers = app.class.timers.map { |t| Schedule.new(t.interval, t.block, clock.call + t.interval) }
      refresh
    end

    def running? = !@context.quit

    def run(terminal)
      parser = Keys.new
      terminal.open do
        terminal.title = app.class.title if app.class.title
        @painted = nil
        paint(terminal)
        nil while running? && step(terminal, parser)
      end
    end

    def next_due = @timers.map(&:due).min

    # Fires each timer that is due, once even if it is late.
    def tick
      now = @clock.call
      due = @timers.select { |timer| timer.due <= now + EPSILON }
      due.each do |timer|
        break unless running?

        timer.due += timer.interval
        timer.due = now + timer.interval if timer.due <= now + EPSILON
        app.instance_exec(&timer.block)
      end
      refresh unless due.empty?
      !due.empty?
    end

    def press(key)
      return unless running?

      dispatch(key)
      refresh if running?
    end

    def resize(width, height)
      @width = width
      @height = height
    end

    def canvas
      Canvas.new(@width, @height).tap { |canvas| @root.render(canvas, Rect.new(0, 0, @width, @height)) }
    end

    private

    # Waits for input or a timer; false once there is nothing more to read.
    def step(terminal, parser)
      data = terminal.read(wait)
      return false if data == :eof

      keys = data ? parser.feed(data) : parser.flush
      keys.each { |key| press(key) }
      fired = tick
      paint(terminal) if fired || !keys.empty? || terminal.size != [@width, @height]
      true
    end

    def wait = next_due ? (next_due - @clock.call).clamp(0, IDLE) : IDLE

    # Writes what differs from the screen; an unchanged view costs nothing.
    def paint(terminal)
      return unless running?

      resize(*terminal.size)
      current = canvas
      output = current.diff(@painted)
      terminal.write(output) unless output.empty?
      @painted = current
    end

    # Rebuilds the widget tree from state, then settles which widget has focus.
    def refresh
      build
      focus = resolve_focus
      if focus != @context.focus
        @context.focus = focus
        build # so that `focused?` was right while building
      end
      @focusables.find { |widget| widget.key == focus }&.focused = true
    end

    def build
      @root = @context.build(Widgets::Vertical.new) { app.instance_exec(&@view) }
      @focusables = []
      @root.each { |widget| @focusables << widget if widget.is_a?(Widgets::Focusable) }
    end

    def resolve_focus
      return if @context.blurred

      keys = @focusables.map(&:key)
      keys.include?(@context.focus) ? @context.focus : keys.first
    end

    def dispatch(key)
      return if @focusables.find(&:focused)&.handle(key)

      if (binding = @bindings[key])
        app.instance_exec(key, &binding)
      elsif %i[tab shift_tab].include?(key) && !@focusables.empty?
        cycle_focus(key == :tab ? 1 : -1)
      elsif key == :ctrl_c
        app.quit
      elsif @catch_all
        app.instance_exec(key, &@catch_all)
      end
    end

    def cycle_focus(step)
      keys = @focusables.map(&:key).uniq
      current = keys.index(@context.focus) || (step.positive? ? -1 : 0)
      @context.focus_on(keys[(current + step) % keys.size])
    end
  end
end
