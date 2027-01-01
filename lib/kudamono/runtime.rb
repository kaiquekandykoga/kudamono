# frozen_string_literal: true

require_relative "canvas"
require_relative "error"
require_relative "keys"
require_relative "painter"
require_relative "pointer"
require_relative "sequence"
require_relative "terminal"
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
    # What the mouse may be asked for.
    MOUSE_MODES = [true, false, nil, :hover].freeze
    # How soon after a press another at the same cell counts with it.
    CLICK_WAIT = 0.4
    # :click and the like only name what the mouse does, in `keys:`.
    MOUSE_NAMES = %i[click right_click middle_click double_click drag move].freeze
    # A view can move the focus on every build, so there has to be an end.
    MAX_BUILDS = 5
    # What `every` declares, and a run's schedule for it.
    Timer = Data.define(:interval, :block, :condition)
    # Not due at all while its condition is false.
    Schedule = Struct.new(:interval, :block, :condition, :due)

    attr_reader :app

    def initialize(app, clock: nil, inline: false, mouse: false)
      unless MOUSE_MODES.include?(mouse)
        raise ArgumentError, "mouse needs true, false or :hover, not #{mouse.inspect}"
      end

      @app = app
      # What the terminal is opened with.
      @modes = inline ? { inline: true } : {}
      @modes[:mouse] = mouse if mouse && !inline
      @modes[:focus] = true if app.class.kudamono(:bindings).values_at(:focus, :blur).any?
      @context = app.kudamono
      @view = app.class.view or raise Error, "#{app.class} has no view; declare one with `view do ... end`"
      @modes[:scheme] = true if @context.asks_background?
      @bindings = app.class.kudamono(:bindings)
      @catch_all = app.class.kudamono(:catch_all)
      @helps = app.class.kudamono(:helps)
      # Right for the first build too, unless a layout describes something.
      @context.help = Help.usable([], @helps, @bindings)
      @watcher = Watcher.new(app, app.class.kudamono(:watchers))
      @screen = nil
      # The name of the counted list around the focus, the innermost that has one.
      @list = nil
      # The focus as last settled.
      @settled = nil
      # The last press of the left button: its cell, its time and how many in a row.
      @last_press = nil
      # What the terminal was last told of the progress.
      @progressed = nil
      # The keys of a sequence pressed so far, while it waits for the rest.
      @pending = nil
      # Where the mouse was last reported, while it reports every move.
      @pointer = nil
      @clock = clock
      @context.begin_run(clock, inline?)
      @states = app.class.kudamono(:defaults)
      @timers = app.class.kudamono(:timers).map do |t|
        Schedule.new(t.interval, t.block, t.condition, (clock.call + t.interval unless t.condition))
      end
    end

    def running? = !@context.quit

    def run(terminal)
      outer = Thread.current.thread_variable_get(:kudamono_runtime)
      outer&.make_way(self)
      Thread.current.thread_variable_set(:kudamono_runtime, self)
      @terminal = terminal
      serve(terminal)
    ensure
      Thread.current.thread_variable_set(:kudamono_runtime, outer)
      outer&.resume
    end

    # For a run that begins inside this one: the mouse goes off if its own is another,
    # and an inline one belongs below the prompt, not on an alternate screen.
    def make_way(inner)
      @terminal.mouse_off if mouse? && inner.mouse != mouse
      @terminal.leave_screen if running? && inner.inline? && !inline?
    end

    # Takes the terminal back from a run that began inside this one.
    def resume
      return unless running?

      @terminal.resume
      @context.redraw = true
      ask_background_again
    end

    def next_due = scheduled.filter_map(&:due).min

    # Fires each timer and delay that is due, once even if it is late, the earliest
    # first and otherwise in the order declared or asked for.
    def tick
      now = @clock.call
      due = scheduled.select { |timer| timer.due && timer.due <= now + EPSILON }
      # Rounded, so that the error of adding up intervals doesn't decide the order.
      due.sort_by.with_index { |timer, index| [timer.due.round(6), index] }.each do |timer|
        break unless running?

        timer.is_a?(Delay) ? run_delayed(timer) : fire(timer, now)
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

    # Returns true if the view was to be built again for it.
    def press(key)
      return learn_background(key.light ? :light : :dark) if key.is_a?(Keys::Background)
      return window_changed(key.focused ? :focus : :blur) if key.is_a?(Keys::Window)
      return false unless running? && usable?(key)

      changed = key.is_a?(Keys::Mouse) ? point(key) : (strike_apart(key) || true)
      refresh if changed && running?
      changed
    end

    # Has the next press be the first of its row, as for tests that click.
    def forget_presses
      @last_press = nil
    end

    # Draws the view again for what changed outside of an event.
    def rebuild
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

    def canvas(marking: false)
      area = Rect.new(0, 0, @screen.width, canvas_height)
      Canvas.new(area.width, area.height, marking: marking).tap { |canvas| @root.render(canvas, area) }
    end

    # What has been said since the last call, each drawn as high as it is.
    def take_said
      @context.take_said.map do |root|
        height = root.natural_height(@screen.width)
        height = @screen.height unless height.finite?
        area = Rect.new(0, 0, @screen.width, height)
        Canvas.new(area.width, area.height).tap { |canvas| root.render(canvas, area) }
      end
    end

    def inline? = @modes.key?(:inline)

    def mouse = @modes[:mouse]

    def mouse? = @modes.key?(:mouse)

    private

    def scheduled = @timers + @context.delays

    # One that an earlier block of this tick cancelled is no longer there.
    def run_delayed(delay)
      @context.run_block(app, delay.block) if @context.delays.delete(delay)
    end

    def fire(timer, now)
      # An earlier timer of this tick may have turned the condition off.
      return timer.due = nil unless holds?(timer.condition)

      timer.due += timer.interval
      timer.due = now + timer.interval if timer.due <= now + EPSILON
      @context.run_block(app, timer.block)
    end

    def holds?(condition)
      return true unless condition
      return @context.state[condition] if @states.key?(condition)

      @context.run_block(app, condition.to_proc)
    end

    # Starts the conditional timers whose condition has become true, and stops those
    # whose condition no longer is.
    def arm
      @timers.each do |timer|
        next unless timer.condition

        timer.due = holds?(timer.condition) ? timer.due || (@clock.call + timer.interval) : nil
      end
    end

    # The terminal's answer is no key: it only ever changes the colours.
    def learn_background(background)
      # Also once the app has quit, so that leaving doesn't wait for it.
      @terminal&.background_answered
      return false unless running? && @context.asks_background? && background != @context.background

      @context.background = background
      refresh
      true
    end

    # The window's news is for the app's own bindings, and nothing else.
    def window_changed(name)
      binding = @bindings[name]
      return false unless running? && binding

      @context.run_block(app, binding, name)
      refresh if running?
      true
    end

    # Inline, as high as the view is, within the screen.
    def canvas_height
      return @screen.height unless inline?

      [@root.natural_height(@screen.width).clamp(1, nil), @screen.height].min
    end

    # Another program may have left the mouse on, so its reports may come unasked.
    def usable?(key) = !MOUSE_NAMES.include?(key) && (mouse? || !key.is_a?(Keys::Mouse))

    # One run on the terminal, from opening to restoring it.
    def serve(terminal)
      parser = Keys.new(kitty: terminal.keyboard?)
      @context.restart
      # A copy or a notification made when nothing ran was made for nothing.
      @context.take_unsent
      @context.take_notifications
      terminal.open(**@modes) do
        @context.wake = terminal.method(:wake)
        @context.suspender = method(:suspend)
        set_title(terminal)
        ask_background(terminal) if @context.asks_background?
        @painter = Painter.new(inline: inline?, colours: terminal.colours, underlines: terminal.underlines?)
        resize(*terminal.size)
        paint(terminal)
        nil while running? && step(terminal, parser)
      end
    ensure
      # Around `open` too: a terminal that can't be opened ends the run as well.
      @context.wake = @context.suspender = nil
      @context.finish_run
    end

    # Before the first build, which goes by the guess until the answer comes.
    def ask_background(terminal)
      @context.background = terminal.background
      terminal.ask_background
    end

    def set_title(terminal)
      terminal.title = app.class.title if app.class.title
    end

    # Waits for input or a timer; false once there is nothing more to read.
    def step(terminal, parser)
      data = terminal.read(wait)
      return false if data == :eof

      resized = resize(*terminal.size)
      keys = latest(read_keys((data unless data == :wake), parser))
      pressed = keys.count { |key| press(key) }
      posted = deliver
      fired = tick
      paint(terminal) if resized || posted || fired || pressed.positive?
      true
    end

    # Of the moves, or the drags, that arrived together only the last one counts.
    def latest(keys)
      keys.reject.with_index { |key, index| motion(key) && motion(keys[index + 1]) == motion(key) }
    end

    # :drag or :move for a report of the pointer's motion, else nil.
    def motion(key)
      key.action if key.is_a?(Keys::Mouse) && %i[drag move].include?(key.action)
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
      # What the terminal says on its own during a paste is no part of what was pasted.
      answer = lone_key(data) if parser.pasting?
      return [answer] if answer.is_a?(Keys::Background) || answer.is_a?(Keys::Window)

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
      # A mouse report is no key that was pressed.
      !key.nil? && !key.is_a?(Keys::Mouse) && (!text?(Keys.plain(key) || key) || pause >= PASTE_WAIT - EPSILON)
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
      # Also when the app has just quit.
      send_copy(terminal)
      @context.take_notifications.each { |text| terminal.notify(text) }
      return print_said(terminal) unless running?

      send_progress(terminal)

      if @context.redraw
        take_back(terminal) if @painter.painted?
        @painter.forget
      end
      # The mode goes with a paint of everything, as the screen may then be anything,
      # even out of the mode: a program run from a block leaves it on exit.
      output = @painter.paint(canvas, @screen, terminal.mode, said_rows(terminal))
      terminal.write(output) unless output.empty?
      @context.redraw = false
    end

    # What was said just before the app quit, which has no region any more.
    def print_said(terminal)
      @painter.forget if @context.redraw
      output = @painter.print_above(said_rows(terminal), @screen)
      terminal.write(output) unless output.empty?
    end

    def said_rows(terminal)
      take_said.flat_map { |canvas| canvas.printed(colours: terminal.colours, underlines: terminal.underlines?) }
    end

    # The screen may be anything after the block, so all of it is painted again.
    def suspend(&block)
      @terminal.suspend(&block)
    ensure
      @context.redraw = true
      ask_background_again
    end

    # A change of the theme is only reported while the reports are on, so one made
    # while the terminal was away has to be asked about.
    def ask_background_again
      @terminal.ask_background if @context.asks_background?
    end

    # Ctrl+Z, which raw mode leaves to the app: stops it as it would any program.
    def stop
      return unless @terminal && Signal.list.key?("TSTP")

      suspend { @terminal.stop_job }
    end

    # OSC 52, which puts its text on the clipboard.
    def send_copy(terminal)
      text = @context.take_unsent
      terminal.write("\e]52;c;#{[text].pack("m0")}\a") if text
    end

    # The terminal is only told by an app that asks, and leaves out what it shows already.
    def send_progress(terminal)
      value = @context.progress
      terminal.progress = value if value || @progressed
      @progressed = value
    end

    # What a program run by the app may have changed, besides what the paint redoes.
    def take_back(terminal)
      terminal.reclaim
      set_title(terminal)
    end

    # Rebuilds the widget tree from state, then settles which widget has focus.
    def refresh
      @watcher.run
      # The first build always happens, as painting needs a tree.
      return unless running? || !@root

      1.upto(MAX_BUILDS) do |count|
        settle_view
        break unless outdated_by_draw? && count < MAX_BUILDS
      end
      arm
    end

    def settle_view
      focus = build_focused
      # Not sooner: an input can be missing just from an earlier build, which ran
      # with a focus that turned out not to be usable.
      @context.forget_unused
      # What is typed after coming back is not part of the step from before.
      @context.interrupt_history(@settled) unless @settled == focus
      @settled = focus
      @focusables.find { |widget| widget.key == focus }&.focused = true
      show_sought(focus)
      @list = path_to_focus(focus).reverse_each.find { |widget| widget.counted? && widget.key }&.key
    end

    # Has the next draw bring what `focus` asked for into sight, if it has got the focus.
    def show_sought(focus)
      sought = @context.take_sought
      lists_around(focus).each(&:refocus) if sought && sought == focus
    end

    # What the view asks about itself that is only known once it is drawn: which keys
    # a list takes, and what is under a pointer that stays where it is. Draws the view
    # only if one of them matters; true if it has to be built again.
    def outdated_by_draw?
      return false unless running? && @screen

      help = help_waits_for_draw?
      return false unless help || @pointer

      marked
      # Both, as each also takes note of what is so now.
      [help && outdated_help?, @pointer && hover(Pointer.at(@root, marked, *@pointer))].any?
    end

    def help_waits_for_draw?
      path = path_to_focus(@context.focus)
      # Which keys a list or a text of several lines takes depends on its size on the screen.
      sized = path.any?(Widgets::Scrolled) || path.any?(Widgets::MultilineInput)
      sized && !(@helps.empty? && path.all? { |widget| widget.descriptions.empty? })
    end

    def usable_help(focus)
      path = path_to_focus(focus)
      Help.usable(path, @helps, @bindings, (@pending if goes_on?(path, @pending)))
    end

    # Whether a sequence that can be had from here follows what is pending. The focus
    # may have moved to where none does, and then the next key only ends the wait.
    def goes_on?(path, pending)
      return false unless pending

      path.grep(Widgets::Layout).any? { |layout| layout.begins?(pending) } || Sequence.begins?(@bindings, pending)
    end

    def outdated_help? = @context.outdated_help?(usable_help(@context.focus))

    # Builds again while the focus, or `help`, turns out to be another than the
    # build was told, so that they were right while building, and while the view changes
    # watched state, so that its blocks have run. Returns the focus.
    def build_focused
      started = nil
      1.upto(MAX_BUILDS) do |count|
        build
        # Before resolving, which drops a request that can't be had.
        told = started ? started.first : @context.focus
        focus = resolve_focus
        @context.settle_focus
        # A request for what can't be had is made again by every build.
        done = focus == told
        @context.focus = focus
        outdated = outdated_help?
        return focus if count == MAX_BUILDS || !running?

        if @watcher.pending?
          @watcher.run
          return focus unless running?

          # The blocks may have asked for another focus, as before a first build.
          started = nil
        elsif done && !outdated
          return focus
        else
          started = [focus]
        end
      end
    end

    def focusable(key) = @focusables.find { |widget| widget.key == key }

    def path_to_focus(focus)
      focused = focusable(focus)
      focused ? @root.path_to(focused) : []
    end

    def build
      @marked = nil
      @root = @context.build(Widgets::Vertical.new) { @context.run_block(app, @view) }
      @focusables = @root.focusables
    end

    # Keeps the focus if it can be used. If not, goes back to what was most
    # recently covered that is uncovered again, then to where it was before a
    # request that can't be met, or else to the first one.
    def resolve_focus
      present = @root.enum_for(:each).filter_map(&:key)
      @context.drop_missing_requests(present)
      # A request for a name the view lacks leaves a blur as it was.
      @context.blurred = true if @context.previously_blurred? && !present.include?(@context.focus)
      reachable = @focusables.map(&:key)
      lift_blur(present, reachable)
      remember_covered(present, reachable)
      # Only now that what they asked for is remembered.
      @context.drop_unreachable_requests(present, reachable)
      focus = kept_or_recalled(present, reachable) unless @context.blurred
      @context.covered.reject! { |entry| keys_of(entry).intersect?(reachable) }
      focus
    end

    # A blur made in a layer goes with that layer, so what it covered returns.
    def lift_blur(present, reachable)
      return unless @context.blurred && !@context.asked?(present)
      return if Array(@context.reachable).intersect?(present)

      @context.blurred = false if @context.covered.any? { |entry| keys_of(entry).intersect?(reachable) }
    end

    def remember_covered(present, reachable)
      covered = @context.covered
      covered.select! { |entry| keys_of(entry).intersect?(present) }
      # What was focused before a request is older than what was asked for.
      held = [@context.previous_focus, @context.focus].select do |key|
        present.include?(key) && !reachable.include?(key)
      end
      held.each do |key|
        covered.delete(key)
        covered << key
      end
      forget_asked_for(held)
      remember_blur(present - reachable) if held.empty?
      @context.reachable = reachable
    end

    # What is asked for while covered is shown when it gets the focus, unlike what had it.
    def forget_asked_for(held)
      asked = @context.focus
      return if asked == @context.previous_focus || !held.include?(asked) || !@context.asked_for?(asked)

      node = @root.enum_for(:each).find { |widget| widget.key == asked }
      @root.path_to(node).grep(Widgets::Scrolled).each(&:forget_aside)
    end

    # Only what has just been covered: the rest is accounted for, or never was in reach.
    def remember_blur(hidden)
      return unless @context.blurred || @context.previously_blurred?

      hidden &= @context.reachable if @context.reachable
      @context.covered << Context::Blur.new(hidden) unless hidden.empty?
    end

    def keys_of(entry) = entry.is_a?(Context::Blur) ? entry.keys : [entry]

    def kept_or_recalled(present, reachable)
      current = @context.focus
      return current if reachable.include?(current)

      # A row of a counted list that is no longer built leaves the focus to the list.
      recall(reachable, (@list unless present.include?(current)))
    end

    def recall(reachable, list)
      entry = @context.covered.reverse_each.find { |covered| keys_of(covered).intersect?(reachable) }
      case entry
      when Context::Blur
        @context.blurred = true
        nil
      when nil
        [@context.previous_focus, list].find { |key| key && reachable.include?(key) } || reachable.first
      else
        lists_around(entry).each { |list| list.recall(entry) }
        entry
      end
    end

    # The tree drawn once for the mouse, until it is built again.
    def marked = @marked ||= canvas(marking: true)

    # Presses with a key or a paste between them are no double click.
    def strike_apart(key)
      forget_presses
      strike(key)
    end

    # A press, a drag, a move or a turn of the wheel, by what is under the pointer
    # now; false if nothing came of it.
    def point(event)
      return false if event.action == :move && mouse != :hover

      @pointer = [event.x, event.y] if mouse == :hover
      pointer = Pointer.at(@root, marked, event.x, event.y)
      case event.action
      when :move then hover(pointer)
      when :drag
        forget_presses unless @last_press&.first == [event.x, event.y]
        [hover(pointer), drag(event.x, event.y)].any?
      when :click
        @pending = nil
        click(pointer, event)
        true
      when :right_click, :middle_click
        @pending = nil
        other_click(pointer, event.action)
        true
      when :left, :right
        forget_presses
        !!pointer&.pan(event.action)
      else
        forget_presses
        wheel(pointer, event.action) if pointer
        true
      end
    end

    # True if the pointer is over other things than before. Without reports of its
    # moves, what was clicked would stay hovered for good.
    def hover(pointer)
      return false unless mouse == :hover

      over = pointer ? pointer.hovered : Set[]
      return false if over == @context.hover

      @context.hover = over
      true
    end

    def click(pointer, event)
      count = count_press(event.x, event.y)
      # Taken from the tree that was pressed, before the click changes anything.
      @grab = pointer&.grab
      focus_under(pointer) or return

      pointer.click
      pointer.repeated(count) if running?
    end

    # A right or middle click presses no button, moves no cursor and starts no drag.
    def other_click(pointer, name)
      @last_press = @grab = nil
      focus_under(pointer)&.run_keys(name)
    end

    # Focuses what the pointer is over, and gives it back, if there is any.
    def focus_under(pointer)
      hover(pointer)
      return unless pointer

      target = pointer.innermost(@focusables)
      focus_clicked(target) if target
      pointer
    end

    # 1, 2 or 3 for a press, going by the ones just before it at the cell.
    def count_press(x, y)
      now = @clock.call
      cell, time, count = @last_press
      count = cell == [x, y] && now - time <= CLICK_WAIT + EPSILON ? (count % 3) + 1 : 1
      @last_press = [[x, y], now, count]
      count
    end

    # A click doesn't scroll sideways, and one in an input no list around it: what was
    # clicked is in sight.
    def focus_clicked(target)
      lists = lists_around(target.key)
      lists = lists.select(&:sideways?) unless target.edit_mark
      lists.each { |list| list.note_focus(target.key) }
      @context.focus_on(target.key)
    end

    # To the widget that was pressed, or else to the layout around it with a :drag.
    def drag(x, y)
      return false unless @grab

      widget = reached(@grab.widget(@root))
      return true if widget&.drag(x, y)

      layout = reached(@grab.layout(@root))
      return false unless layout&.drags?

      rect = marked.rect_of(layout)
      layout.dragged(x - rect.x, y - rect.y)
      true
    end

    # The node if it is drawn and not covered by now; else nil.
    def reached(node)
      node if node && marked.rect_of(node) && !Pointer.covered?(@root.path_to(node))
    end

    # The wheel is :up or :down for what is under it, and then for the bindings.
    def wheel(pointer, key)
      return if pointer.scroll(key)

      binding = @bindings[key]
      @context.run_block(app, binding, key) if binding
    end

    # A key that isn't the next of a sequence ends the wait, and is then handled as
    # any other, but for Escape, which only ends it. A paste ends it too.
    def strike(key)
      prefix, @pending = @pending, nil
      return if prefix && !key.is_a?(Keys::Paste) && (go_on(prefix, key) || key == :esc)

      dispatch(key)
    end

    # The next key of a sequence is offered to the sequences before all else.
    def go_on(prefix, key)
      [key, Keys.plain(key)].compact.any? { |tried| take_sequence("#{prefix} #{Sequence.written(tried)}") }
    end

    # To the layouts around the focus, the innermost first, and then to the bindings.
    def take_sequence(name)
      layouts_around_focus.any? { |layout| layout.handle(name) || (layout.begins?(name) && wait_after(name)) } ||
        run_binding(name)
    end

    def layouts_around_focus
      focused = @focusables.find(&:focused) or return []
      @root.path_to(focused).grep(Widgets::Layout).reverse
    end

    # The exact binding of a key, or else a wait for the rest of a sequence.
    def run_binding(key)
      binding = @bindings[key]
      return wait_after(key) if !binding && Sequence.begins?(@bindings, key)
      return false unless binding

      @context.run_block(app, binding, key)
      true
    end

    def wait_after(key)
      @pending = Sequence.written(key)
      true
    end

    # A modified key that nothing takes is tried again without the modifier. The
    # catch-all gets what is left, as it was.
    def dispatch(key)
      return if take(key)
      return dispatch_paste(key.text) if key.is_a?(Keys::Paste)

      plain = Keys.plain(key)
      return if plain && take(plain)

      @context.run_block(app, @catch_all, key) if @catch_all
    end

    # Offers the key to the widgets, the bindings and the defaults; true if
    # one of them took it.
    def take(key)
      return true if widgets_take?(key) || run_binding(key)

      # Shift+Tab is ESC TAB on the Linux console, which reads as Alt+Tab.
      if %i[tab shift_tab alt_tab].include?(key) && !@focusables.empty?
        cycle_focus(key == :tab ? 1 : -1)
      elsif key == :ctrl_c
        app.quit
      elsif key == :ctrl_z
        stop
      else
        return false
      end
      true
    end

    # Offers the key to the focused widget, then to the layouts around it, the
    # innermost first.
    def widgets_take?(key)
      focused = @focusables.find(&:focused) or return false
      mark = focused.edit_mark
      taken = @root.path_to(focused).reverse_each.any? { |widget| offer(widget, key) }
      follow_cursor(focused.key) if taken && focused.edit_mark != mark
      taken
    end

    # An exact key of a layout's runs before a sequence that starts with it can be
    # waited for, and that before its own use of the key.
    def offer(widget, key)
      return wait_after(key) if widget.begins?(key) && !widget.bound?(key)

      widget.handle(key)
    end

    # A paste is not a key, so it has no defaults and no catch-all.
    def dispatch_paste(text)
      binding = @bindings[:paste]
      @context.run_block(app, binding, text) if binding
    end

    def cycle_focus(step)
      build_neighbours
      keys = @focusables.map(&:key).uniq
      current = keys.index(@context.focus) || (step.positive? ? -1 : 0)
      key = entered(keys[(current + step) % keys.size], step)
      keep_built(key)
      @context.focus_on(key)
    end

    # A counted list may not have built the rows next to the focus, as after a scroll.
    def build_neighbours
      wanted = rows_around(@context.focus).map { |list, child| list.build_around(child, @screen.height) }
      build if wanted.any?
    end

    # Has the scrolling lists around it keep the edited widget with that key in sight.
    def follow_cursor(key)
      keep_built(key)
      lists_around(key).each { |list| list.follow(key) }
    end

    # Keeps the counted lists around the widget with that key from leaving it unbuilt.
    def keep_built(key)
      rows_around(key).each { |list, child| list.keep_built(child, @screen.height) }
    end

    # Tab into a counted list goes to its first or last row, which may have yet to be
    # built. The rows built may also be those of before a scroll, so the view is built
    # again first, to go by those that the next build has.
    def entered(key, step)
      # Told by name, as each build makes the lists anew.
      seen = lists_around(@context.focus).map(&:key)
      # A list at a time, from the outermost one in; bounded, as names may be shared.
      MAX_BUILDS.times do
        list = lists_around(key).find { |around| around.counted? && !seen.include?(around.key) }
        break unless list

        seen << list.key
        build if list.outdated?(@screen.height)
        show_end(list.key, step)
        key = outermost_row(list.key, step)
      end
      key
    end

    # Moves the list of that name to the end it is entered from, if rows are left to
    # build there, and builds the view with it moved.
    def show_end(name, step)
      return unless focusable(name)&.unbuilt?(step)

      @context.scroll(name, step.positive? ? :home : :end)
      build
    end

    # The scrolling layouts that the widget with that key is strictly inside.
    def lists_around(key) = rows_around(key).map(&:first)

    # Each of those layouts, outermost first, with its child that the widget is in.
    def rows_around(key)
      path_to_focus(key).each_cons(2).select { |widget, _| widget.is_a?(Widgets::Scrolled) }
    end

    # The first or last that can have focus inside the list of that name, for a
    # `step` of 1 or -1, or else the list itself.
    def outermost_row(name, step)
      list, *inside = focusable(name)&.focusables
      row = step.positive? ? inside.first : inside.last
      row ? row.key : list&.key || name
    end
  end
end
