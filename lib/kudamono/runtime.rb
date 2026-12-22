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
    # How long the rest of an escape sequence may take, before ESC counts as a key.
    ESCAPE_WAIT = 0.1
    # How long a paste may go without bytes, before its end marker counts as lost.
    PASTE_WAIT = 1
    # During a paste, a read this short after a pause this long looks typed: pasted
    # text comes in big pieces, or in small ones that follow each other quickly.
    KEY_BYTES = 8
    KEY_GAP = 0.02
    # Forgives floating point error when comparing times.
    EPSILON = 1e-9
    Schedule = Struct.new(:interval, :block, :due)

    attr_reader :app

    def initialize(app, clock: nil)
      @app = app
      @context = app.kudamono
      @view = app.class.view or raise Error, "#{app.class} has no view; declare one with `view do ... end`"
      @bindings = app.class.bindings
      @catch_all = app.class.catch_all
      @screen = nil
      @clock = clock
      @timers = app.class.timers.map { |t| Schedule.new(t.interval, t.block, clock.call + t.interval) }
    end

    def running? = !@context.quit

    def run(terminal)
      parser = Keys.new
      terminal.open do
        @context.wake = terminal.method(:wake)
        terminal.title = app.class.title if app.class.title
        @painted = nil
        resize(*terminal.size)
        paint(terminal)
        nil while running? && step(terminal, parser)
      ensure
        @context.wake = nil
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

    # Runs the posts waiting now, so that a flood can't lock out the keys.
    def deliver
      waiting = @context.posts.size
      waiting.times do
        break unless running?

        app.instance_exec(&@context.posts.pop)
      end
      refresh if waiting.positive? && running?
      waiting.positive?
    end

    def press(key)
      return unless running?

      dispatch(key)
      refresh if running?
    end

    # Sets the screen's size and, if that changed it, rebuilds the view and
    # returns true. The view first runs here, once the size is known.
    def resize(width, height)
      screen = Rect.new(0, 0, width, height)
      return false if screen == @screen

      @context.screen = @screen = screen
      refresh
      true
    end

    def canvas
      Canvas.new(@screen.width, @screen.height).tap { |canvas| @root.render(canvas, @screen) }
    end

    private

    # Waits for input or a timer; false once there is nothing more to read.
    def step(terminal, parser)
      data = terminal.read(wait)
      return false if data == :eof

      resized = resize(*terminal.size)
      keys = read_keys((data unless data == :wake), parser)
      keys.each { |key| press(key) }
      posted = deliver
      fired = tick
      paint(terminal) if resized || posted || fired || !keys.empty?
      true
    end

    # What the parser holds unfinished is flushed at a deadline, not on an empty
    # read: a read also ends early for a timer.
    def read_keys(data, parser)
      return feed(data, parser) if data
      return [] unless overdue?

      @deadline = nil
      parser.flush
    end

    # Typed bytes don't push a paste's deadline back, or typing would keep the
    # keyboard locked after a lost end marker; a typed Ctrl+C ends it at once.
    def feed(data, parser)
      typed = parser.pasting? && typed?(data)
      @heard = @clock.call
      keys = typed && (data == "\x03" || overdue?) ? parser.flush : []
      keys.concat(parser.feed(data))
      unless typed && parser.pasting?
        patience = patience_for(parser)
        @deadline = (@clock.call + patience if patience)
      end
      keys
    end

    def typed?(data) = data.bytesize <= KEY_BYTES && @clock.call - @heard >= KEY_GAP - EPSILON

    def overdue? = @deadline && @clock.call >= @deadline - EPSILON

    # How long to wait for the rest of what the parser holds; nil if nothing.
    def patience_for(parser)
      if parser.pasting?
        PASTE_WAIT
      elsif parser.pending_escape?
        ESCAPE_WAIT
      end
    end

    def wait
      return 0 unless @context.posts.empty?

      wake = [next_due, @deadline].compact.min
      wake ? (wake - @clock.call).clamp(0, IDLE) : IDLE
    end

    # Writes what differs from the screen; an unchanged view costs nothing.
    def paint(terminal)
      return unless running?

      current = canvas
      output = current.diff(@context.redraw ? nil : @painted)
      terminal.write(output) unless output.empty?
      @painted = current
      @context.redraw = false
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
      return dispatch_paste(key.text) if key.is_a?(Keys::Paste)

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

    # A paste is not a key, so it has no defaults and no catch-all.
    def dispatch_paste(text)
      binding = @bindings[:paste]
      app.instance_exec(text, &binding) if binding
    end

    def cycle_focus(step)
      keys = @focusables.map(&:key).uniq
      current = keys.index(@context.focus) || (step.positive? ? -1 : 0)
      @context.focus_on(keys[(current + step) % keys.size])
    end
  end
end
