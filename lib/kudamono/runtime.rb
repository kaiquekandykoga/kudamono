# frozen_string_literal: true

require_relative "canvas"
require_relative "error"
require_relative "keys"
require_relative "watcher"

module Kudamono
  # Drives one app: builds the view, dispatches keys and renders.
  class Runtime
    MONOTONIC = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
    # The longest wait for input, so resizes are noticed.
    IDLE = 0.1
    # How long the rest of an escape sequence may take, before ESC counts as a key.
    ESCAPE_WAIT = 0.1
    # During a paste, only a read after a pause of KEY_GAP can be a key press, and
    # only one of PASTE_WAIT can be a typed character: pasted text comes faster.
    KEY_GAP = 0.02
    PASTE_WAIT = 1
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
      @watcher = Watcher.new(app, app.class.watchers)
      @screen = nil
      @clock = clock
      @timers = app.class.timers.map { |t| Schedule.new(t.interval, t.block, clock.call + t.interval) }
    end

    def running? = !@context.quit

    def run(terminal)
      parser = Keys.new
      @context.restart
      terminal.open do
        @context.wake = terminal.method(:wake)
        terminal.title = app.class.title if app.class.title
        @painted = nil
        resize(*terminal.size)
        paint(terminal)
        nil while running? && step(terminal, parser)
      ensure
        @context.wake = nil
        @context.finish_run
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
        @context.run_block(app, timer.block)
      end
      refresh if !due.empty? && running?
      !due.empty?
    end

    # Runs the posts waiting now, so that a flood can't lock out the keys.
    def deliver
      waiting = @context.posts.size
      waiting.times do
        break unless running?

        @context.run_block(app, @context.posts.pop)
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
    # read: a read also ends early for a timer. A paste has no deadline.
    def read_keys(data, parser)
      return feed(data, parser) if data
      return [] unless @deadline && @clock.call >= @deadline - EPSILON

      @deadline = nil
      parser.flush
    end

    def feed(data, parser)
      keys = parser.pasting? && typed?(data, parser) ? parser.flush : []
      @heard = @clock.call
      keys.concat(parser.feed(data))
      @deadline = (@heard + ESCAPE_WAIT if parser.pending_escape?)
      keys
    end

    def typed?(data, parser)
      pause = @clock.call - @heard
      return false if pause < KEY_GAP - EPSILON || parser.continues_paste_end?(data)

      key = lone_key(data)
      !key.nil? && (!text?(key) || pause >= PASTE_WAIT - EPSILON)
    end

    # The key, if `data` is exactly one whole key; a longer read can't be.
    def lone_key(data)
      return if data.bytesize > Keys::LONGEST_SEQUENCE

      parser = Keys.new
      found = parser.feed(data) + parser.flush # a lone ESC is a key only once flushed
      found.first if found.size == 1 && !found.first.is_a?(Keys::Paste)
    end

    def text?(key) = key.is_a?(String) || key == :enter || key == :tab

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
      @watcher.run
      # The first build always happens, as painting needs a tree.
      return unless running? || !@root

      build
      focus = resolve_focus
      @context.settle_focus
      if focus != @context.focus
        @context.focus = focus
        build if running? # so that `focused?` was right while building
      end
      # Not sooner: an input can be missing just from the first of two builds,
      # which ran with a focus that turned out not to be usable.
      @context.forget_unused
      @focusables.find { |widget| widget.key == focus }&.focused = true
    end

    def build
      @root = @context.build(Widgets::Vertical.new) { @context.run_block(app, @view) }
      @focusables = @root.focusables
    end

    # Keeps the focus if it can be used. If not, goes back to the widget most
    # recently covered that is uncovered again, then to where it was before a
    # request that can't be met, or else to the first one.
    def resolve_focus
      present = @root.enum_for(:each).grep(Widgets::Focusable).map(&:key)
      # A request for a name the view lacks leaves a blur as it was.
      @context.blurred = true if @context.previously_blurred? && !present.include?(@context.focus)
      return if @context.blurred

      reachable = @focusables.map(&:key)
      remember_covered(present, reachable)
      current = @context.focus
      focus = reachable.include?(current) ? current : recall(reachable)
      @context.covered.reject! { |key| reachable.include?(key) }
      focus
    end

    def remember_covered(present, reachable)
      covered = @context.covered
      covered.select! { |key| present.include?(key) }
      # What was focused before a request is older than what was asked for.
      [@context.previous_focus, @context.focus].each do |key|
        next unless present.include?(key) && !reachable.include?(key)

        covered.delete(key)
        covered << key
      end
    end

    def recall(reachable)
      covered = @context.covered.reverse_each.find { |key| reachable.include?(key) }
      return covered if covered

      previous = @context.previous_focus
      reachable.include?(previous) ? previous : reachable.first
    end

    def dispatch(key)
      return if @focusables.find(&:focused)&.handle(key)
      return dispatch_paste(key.text) if key.is_a?(Keys::Paste)

      if (binding = @bindings[key])
        @context.run_block(app, binding, key)
      elsif %i[tab shift_tab].include?(key) && !@focusables.empty?
        cycle_focus(key == :tab ? 1 : -1)
      elsif key == :ctrl_c
        app.quit
      elsif @catch_all
        @context.run_block(app, @catch_all, key)
      end
    end

    # A paste is not a key, so it has no defaults and no catch-all.
    def dispatch_paste(text)
      binding = @bindings[:paste]
      @context.run_block(app, binding, text) if binding
    end

    def cycle_focus(step)
      keys = @focusables.map(&:key).uniq
      current = keys.index(@context.focus) || (step.positive? ? -1 : 0)
      @context.focus_on(keys[(current + step) % keys.size])
    end
  end
end
