# frozen_string_literal: true

require "app_helper"
require "screen_emulator"

class RuntimeTest < AppTestCase
  # Plays back a script: each step is [seconds that pass, bytes read, new size].
  class FakeTerminal
    attr_reader :output, :titles, :timeouts, :size, :now, :state, :wakes, :reclaims, :modes
    attr_accessor :colours, :keyboard, :underlines

    def initialize(*steps)
      @steps = steps
      @output = []
      @titles = []
      @timeouts = []
      @wakes = 0
      @reclaims = 0
      @size = [10, 2]
      @now = 0.0
      @colours = :full
    end

    def open(**modes)
      @modes = modes
      @state = :open
      yield
    ensure
      @state = :restored
    end

    def write(data) = @output << data
    attr_accessor :background

    def ask_background = @output << :asked
    def background_answered = @output << :answered
    def keyboard? = @keyboard
    def underlines? = @underlines
    def mode = Kudamono::Terminal.mode(**@modes, keyboard: keyboard?)
    def resume = @output << :resume
    def leave_screen = @output << :left
    def mouse_off = @output << :mouse_off
    def stop_job = @output << :stopped
    def notify(text) = @output << [:notify, text]
    def progress=(value)
      @output << [:progress, value]
    end

    def suspend
      @output << :given
      yield
    ensure
      @output << :taken
    end
    def reclaim
      @reclaims += 1
    end
    def wake
      @wakes += 1
    end
    def title=(title)
      @titles << title
    end

    def read(timeout)
      @timeouts << timeout
      seconds, bytes, size = @steps.shift || [0, :eof]
      @now += seconds
      @size = size if size
      # A lambda stands for what happens elsewhere during the wait.
      bytes.respond_to?(:call) ? bytes.call : bytes
    end
  end

  def run_app(terminal, &block) = Kudamono.app(&block).new.run(terminal: terminal, clock: -> { terminal.now })

  test "sets the title, paints, and repaints only after changes" do
    terminal = FakeTerminal.new([0, nil], [0, "a"], [0, nil])
    app = run_app(terminal) do
      title "Demo"
      state seen: ""
      on { |key| state.seen += key }
      view { label "[#{state.seen}]" }
    end
    assert_equal "a", app.state.seen
    assert_equal ["Demo"], terminal.titles
    assert_equal 2, terminal.output.size
    assert_include terminal.output.first, "\e[2J"
    assert_not_include terminal.output.last, "\e[2J"
  end

  test "repaints fully when the size changes" do
    terminal = FakeTerminal.new([0, nil, [8, 3]])
    run_app(terminal) { view { label "x" } }
    assert_equal 2, terminal.output.size
    assert_include terminal.output.last, "\e[2J"
  end

  test "stops at quit, ignoring the rest of the input" do
    terminal = FakeTerminal.new([0, "+q+"], [0, "+"])
    app = run_app(terminal) do
      state count: 0
      on("+") { state.count += 1 }
      on("q") { quit }
      view { label state.count }
    end
    assert_equal 1, app.state.count
    assert_equal 1, terminal.timeouts.size
  end

  test "a lone escape is flushed when input pauses" do
    terminal = FakeTerminal.new([0, "\e"], [0.1, nil])
    app = run_app(terminal) do
      state got: []
      on(:esc) { |key| state.got << key }
      view { label "" }
    end
    assert_equal [:esc], app.state.got
  end

  # Every key the app got, with the time it got it.
  def keys_pressed(terminal, interval: nil)
    app = run_app(terminal) do
      state got: []
      every(interval) { nil } if interval
      on { |key| state.got << [key, terminal.now.round(3)] }
      view { label "" }
    end
    app.state.got
  end

  test "an arrow split around a timer is still an arrow" do
    terminal = FakeTerminal.new([0, "\e"], [0.05, nil], [0.01, "[A"])
    assert_equal [[:up, 0.06]], keys_pressed(terminal, interval: 0.05)
  end

  test "a lone escape is delivered once, though a timer never lets a read wait that long" do
    terminal = FakeTerminal.new([0, "\e"], *[[0.03, nil]] * 6)
    assert_equal [[:esc, 0.12]], keys_pressed(terminal, interval: 0.03)
  end

  test "more bytes of an unfinished sequence push the escape deadline back" do
    terminal = FakeTerminal.new([0, "\e"], [0.08, "["], [0.05, nil], [0.05, nil])
    assert_equal [[:"alt_[", 0.18]], keys_pressed(terminal)
  end

  test "the wait is shortened to the escape deadline" do
    terminal = FakeTerminal.new([0, "\e"], [0.06, nil])
    run_app(terminal) do
      every(0.06) { nil }
      view { label "" }
    end
    assert_equal [0.06, 0.06, 0.04], terminal.timeouts.map { |t| t.round(3) }
  end

  test "bytes that arrive at the escape deadline still complete the sequence" do
    terminal = FakeTerminal.new([0, "\e"], [0.1, "[A"])
    assert_equal [[:up, 0.1]], keys_pressed(terminal)
  end

  test "an arrow or backspace after a lost end marker ends the paste at once" do
    { "\e[A" => :up, "\x7F" => :backspace }.each do |bytes, key|
      terminal = FakeTerminal.new([0, "\e[200~ab"], [0.1, bytes])
      assert_equal [["ab", 0.1], [key, 0.1]], pastes_and_keys(terminal)
    end
  end

  test "a letter after a second's pause ends a paste that lost its end marker" do
    terminal = FakeTerminal.new([0, "\e[200~ab"], [0.99, "c"], [1, "d"], [0, "e"])
    assert_equal [["abc", 1.99], ["d", 1.99], ["e", 1.99]], pastes_and_keys(terminal)
  end

  test "an end marker split anywhere, with any pause, still ends the paste" do
    marker = "\e[201~"
    (1...marker.bytesize).each do |at|
      terminal = FakeTerminal.new([0, "\e[200~ab"], [5, marker[0, at]], [5, marker[at..]], [1, nil])
      assert_equal [["ab", 10.0]], pastes_and_keys(terminal), "split at #{at}"
    end
  end

  test "a modified enter counts as text inside a paste, like enter" do
    terminal = FakeTerminal.new([0, "\e[200~ab"], [0.5, "\e[27;2;13~"], [0.1, "\e[201~"])
    assert_equal [["ab\e[27;2;13~", 0.6]], pastes_and_keys(terminal)
  end

  test "a second escape ends a paste that lost its end marker and is then a key" do
    terminal = FakeTerminal.new([0, "\e[200~ab"], [5, "\e"], [0.1, "\e"], [0.1, nil])
    assert_equal [["ab", 5.1], [:esc, 5.2]], pastes_and_keys(terminal)
  end

  test "a paste start marker read on its own inside a paste is not a key" do
    terminal = FakeTerminal.new([0, "\e[200~ab"], [5, "\e[200~"], [0.1, "\e[201~"])
    assert_equal [["ab\e[200~", 5.1]], pastes_and_keys(terminal)
  end

  test "waits until the next timer, at most a tenth of a second" do
    terminal = FakeTerminal.new([0.1, nil], [0.1, nil], [0.05, nil])
    app = run_app(terminal) do
      state ticks: 0
      every(0.25) { state.ticks += 1 }
      view { label state.ticks }
    end
    assert_equal [0.1, 0.1, 0.05, 0.1], terminal.timeouts.map { |t| t.round(3) }
    assert_equal 1, app.state.ticks
    assert_equal 2, terminal.output.size
  end

  test "a late timer fires once without catching up" do
    terminal = FakeTerminal.new([10, nil], [0.5, nil], [0.5, nil])
    app = run_app(terminal) do
      state ticks: 0
      every(1) { state.ticks += 1 }
      view { label state.ticks }
    end
    assert_equal 2, app.state.ticks
  end

  test "a timer can quit" do
    terminal = FakeTerminal.new([1, nil], [1, nil])
    run_app(terminal) do
      every(1) { quit }
      view { label "x" }
    end
    assert_equal 1, terminal.timeouts.size
  end

  test "intervals must be positive" do
    assert_raise(ArgumentError) { Kudamono.app { every(0) { nil } } }
  end

  test "idle iterations do not render" do
    renders = 0
    trace = TracePoint.new(:call) { |point| renders += 1 if point.method_id == :canvas }
    terminal = FakeTerminal.new([0.1, nil], [0.1, nil], [0.1, nil])
    trace.enable { run_app(terminal) { view { label "x" } } }
    assert_equal 1, renders
  end

  test "the view first runs once the terminal's size is known" do
    terminal = FakeTerminal.new
    app = run_app(terminal) do
      state sizes: []
      view do
        state.sizes << [screen.width, screen.height]
        label "x" * (screen.width - 4)
      end
    end
    assert_equal [[10, 2]], app.state.sizes
    assert_include terminal.output.first, "xxxxxx"
  end

  test "an error in the first build leaves the terminal restored" do
    terminal = FakeTerminal.new
    assert_raise_message("boom") { run_app(terminal) { view { raise "boom" } } }
    assert_equal :restored, terminal.state
  end

  test "a missing view raises before the terminal is touched" do
    terminal = FakeTerminal.new
    assert_raise(Kudamono::Error) { run_app(terminal) { title "x" } }
    assert_nil terminal.state
  end

  test "keys that arrive with a resize see the new size" do
    terminal = FakeTerminal.new([0, "a", [8, 3]])
    app = run_app(terminal) do
      state seen: nil
      on("a") { state.seen = [screen.width, screen.height] }
      view { label "x" }
    end
    assert_equal [8, 3], app.state.seen
  end

  test "reads the terminal's size once per step" do
    terminal = FakeTerminal.new([0, "a", [8, 3]], [0, nil])
    reads = 0
    terminal.define_singleton_method(:size) do
      reads += 1
      super()
    end
    run_app(terminal) { view { label "x" } }
    assert_equal 3, reads # once on opening, then once for each step
  end

  test "the view does not run on idle steps" do
    terminal = FakeTerminal.new([0.1, nil], [0.1, nil], [0.1, nil, [10, 2]])
    app = run_app(terminal) do
      state runs: 0
      view { label state.runs += 1 }
    end
    assert_equal 1, app.state.runs
  end

  test "a resize alone repaints a view that depends on the screen" do
    terminal = FakeTerminal.new([0, nil, [8, 3]])
    run_app(terminal) { view { label "w#{screen.width}" } }
    assert_include terminal.output.last, "w8"
  end

  test "redraw paints every cell again, though the view is unchanged" do
    terminal = FakeTerminal.new([0, "\f"])
    run_app(terminal) do
      on(:ctrl_l) { redraw }
      view { label "x" }
    end
    assert_equal 2, terminal.output.size
    assert_include terminal.output.last, "\e[2J"
    assert_equal terminal.output.first, terminal.output.last
  end

  test "a redraw applies once; the paint after it is a diff" do
    terminal = FakeTerminal.new([0, "\f"], [0, "a"])
    run_app(terminal) do
      state seen: ""
      on(:ctrl_l) { redraw }
      on("a") { state.seen = "a" }
      view { label "x#{state.seen}" }
    end
    assert_equal 3, terminal.output.size
    assert_not_include terminal.output.last, "\e[2J"
    assert_not_include terminal.output.last, "x"
  end

  test "redraw returns nil" do
    terminal = FakeTerminal.new
    app = Kudamono.app { view { label "x" } }.new
    assert_nil app.redraw
    app.run(terminal: terminal, clock: -> { terminal.now })
  end

  test "several redraws before a paint cause one full paint" do
    terminal = FakeTerminal.new([0, "\f\f"], [0, nil])
    run_app(terminal) do
      on(:ctrl_l) { 2.times { redraw } }
      view { label "x" }
    end
    assert_equal 2, terminal.output.size
  end

  test "a redraw before run is covered by the first paint" do
    terminal = FakeTerminal.new([0, "a"])
    app = Kudamono.app do
      state seen: ""
      on("a") { state.seen = "a" }
      view { label "x#{state.seen}" }
    end.new
    app.redraw
    app.run(terminal: terminal, clock: -> { terminal.now })
    assert_equal 2, terminal.output.size
    assert_not_include terminal.output.last, "\e[2J"
  end

  test "an app's own redraw helper is not called by the runtime" do
    terminal = FakeTerminal.new([0, "a"])
    app = run_app(terminal) do
      state calls: 0
      def redraw = state.calls += 1
      view { label "x" }
    end
    assert_equal 0, app.state.calls
  end

  def run_instance(app, terminal) = app.run(terminal: terminal, clock: -> { terminal.now })

  # A step in which another thread posts the block and so ends the wait.
  def posting(app, &block)
    lambda do
      app.post(&block)
      :wake
    end
  end

  test "a post that ends the wait runs and is painted" do
    app = Kudamono.app do
      state seen: "-"
      view { label state.seen }
    end.new
    terminal = FakeTerminal.new([0, posting(app) { state.seen = "posted" }])
    run_instance(app, terminal)
    assert_equal "posted", app.state.seen
    assert_equal 2, terminal.output.size
    assert_include terminal.output.last, "posted"
  end

  test "with nothing posted, neither idle steps nor wake-ups build or paint" do
    terminal = FakeTerminal.new([0.1, nil], [0, :wake], [0, :wake])
    app = run_app(terminal) do
      state runs: 0
      view { label state.runs += 1 }
    end
    assert_equal 1, app.state.runs
    assert_equal 1, terminal.output.size
  end

  test "post wakes the terminal while the app runs, and only then" do
    app = Kudamono.app { view { label "x" } }.new
    app.post { nil }
    terminal = FakeTerminal.new([0, posting(app) { nil }])
    assert_equal 0, terminal.wakes
    run_instance(app, terminal)
    assert_equal 1, terminal.wakes
    app.post { nil }
    assert_equal 1, terminal.wakes
  end

  test "an error in a post is raised from run, with the terminal restored and wake cleared" do
    app = Kudamono.app { view { label "x" } }.new
    app.post { raise "boom" }
    terminal = FakeTerminal.new([0, nil])
    assert_raise_message("boom") { run_instance(app, terminal) }
    assert_equal :restored, terminal.state
    app.post { nil }
    assert_equal 0, terminal.wakes
  end

  test "posts made before run are run by the first step, without waiting" do
    app = Kudamono.app do
      state seen: []
      view { label state.seen.join }
    end.new
    app.post { state.seen << "a" }
    app.post { state.seen << "b" }
    terminal = FakeTerminal.new([0, nil])
    run_instance(app, terminal)
    assert_equal %w[a b], app.state.seen
    assert_equal 0, terminal.timeouts.first
    assert_equal Kudamono::Runtime::IDLE, terminal.timeouts.last
    assert_equal 2, terminal.output.size
  end

  test "many posts waiting cause one build and one paint" do
    app = Kudamono.app do
      state count: 0, runs: 0
      view do
        state.runs += 1
        label state.count
      end
    end.new
    terminal = FakeTerminal.new([0, -> { 50.times { app.post { state.count += 1 } } && :wake }])
    run_instance(app, terminal)
    assert_equal [50, 2], [app.state.count, app.state.runs]
    assert_equal 2, terminal.output.size
  end

  test "a post that posts itself runs once a step, and keys are still handled" do
    app = Kudamono.app do
      state log: []
      def again
        state.log << :post
        post { again }
      end
      on("k") { state.log << :key }
      view { label "" }
    end.new
    app.post { again }
    terminal = FakeTerminal.new([0, nil], [0, "k"], [0, nil])
    run_instance(app, terminal)
    assert_equal %i[post key post post], app.state.log
    assert_equal [0, 0, 0, 0], terminal.timeouts
  end

  test "a post made by a key block runs in the same step" do
    terminal = FakeTerminal.new([0, "a"])
    app = run_app(terminal) do
      state seen: "-"
      on("a") { post { state.seen = "p" } }
      view { label state.seen }
    end
    assert_equal "p", app.state.seen
    assert_equal 2, terminal.output.size
    assert_include terminal.output.last, "p"
  end

  test "the end of input runs no posts" do
    app = Kudamono.app do
      state ran: false
      view { label "x" }
    end.new
    input_ends = lambda do
      app.post { state.ran = true }
      :eof
    end
    terminal = FakeTerminal.new([0, input_ends])
    run_instance(app, terminal)
    assert_false app.state.ran
  end

  test "quit in a post stops the app before the posts and timers after it" do
    app = Kudamono.app do
      state ran: []
      every(1) { state.ran << :timer }
      view { label "x" }
    end.new
    app.post { quit }
    app.post { state.ran << :post }
    terminal = FakeTerminal.new([1, nil], [1, nil])
    run_instance(app, terminal)
    assert_equal [], app.state.ran
    assert_equal 1, terminal.timeouts.size
    assert_equal 1, terminal.output.size
  end

  test "a step handles keys, then posts, then timers" do
    app = Kudamono.app do
      state log: []
      every(1) { state.log << :timer }
      on("k") { state.log << :key }
      view { label "" }
    end.new
    app.post { state.log << :post }
    run_instance(app, FakeTerminal.new([1, "k"]))
    assert_equal %i[key post timer], app.state.log
  end

  test "a lone escape arrives while posts keep coming" do
    app = Kudamono.app do
      state got: []
      on(:esc) { |key| state.got << key }
      view { label "" }
    end.new
    busy = posting(app) { nil }
    terminal = FakeTerminal.new([0, "\e"], [0.05, busy], [0.05, busy])
    run_instance(app, terminal)
    assert_equal [:esc], app.state.got
  end

  test "an arrow split around a wake-up is still an arrow" do
    terminal = FakeTerminal.new([0, "\e"], [0.05, :wake], [0.01, "[A"])
    assert_equal [[:up, 0.06]], keys_pressed(terminal)
  end

  test "an app's own post helper is not called by the runtime" do
    terminal = FakeTerminal.new([0, "a"], [0, :wake])
    app = run_app(terminal) do
      state calls: 0
      def post = state.calls += 1
      view { label "x" }
    end
    assert_equal 0, app.state.calls
  end

  # Every paste and key the app got, with the time it got it.
  def pastes_and_keys(terminal, interval: nil)
    app = run_app(terminal) do
      state got: []
      every(interval) { nil } if interval
      on(:paste) { |text| state.got << [text, terminal.now.round(3)] }
      on { |key| state.got << [key, terminal.now.round(3)] }
      view { label state.got.size }
    end
    app.state.got
  end

  test "a paste start marker split into two slow reads still starts one, with an ordinary wait" do
    terminal = FakeTerminal.new([0, "\e[20"], [0.5, nil], [0.5, nil], [0, "0~rm x\n\e[201~"])
    assert_equal [["rm x\n", 1.0]], pastes_and_keys(terminal)
    assert_equal [Kudamono::Runtime::IDLE] * 3, terminal.timeouts.drop(2)
  end

  test "typed ctrl+c ends an unfinished paste at once and then quits" do
    terminal = FakeTerminal.new([0, "\e[200~ab\e[20"], [0.1, "\x03"], [0, "c"])
    app = run_app(terminal) do
      state got: []
      on(:paste) { |text| state.got << [text, terminal.now.round(3)] }
      view { label "" }
    end
    assert_equal [["ab", 0.1]], app.state.got
    assert_equal 2, terminal.timeouts.size
  end

  test "ctrl+c among other pasted bytes, or right after them, stays part of the paste" do
    terminal = FakeTerminal.new([0, "\e[200~"], [0.1, "0123\x03" "5678"], [0.01, "\x03"], [0.1, "a\x03"], [0.1, "\e[201~"])
    assert_equal [["0123\x035678\x03a\x03", 0.31]], pastes_and_keys(terminal)
  end

  test "a paste trickling in byte by byte for more than a second stays one paste" do
    terminal = FakeTerminal.new([0, "\e[200~"], *[[0.005, "x"]] * 300, [0.005, "\e[201~"])
    assert_equal [["x" * 300, 1.505]], pastes_and_keys(terminal)
  end

  test "big pieces of a paste with long pauses between them stay one paste" do
    piece = "123456789"
    terminal = FakeTerminal.new([0, "\e[200~"], *[[0.9, piece], [0.05, nil]] * 3, [0.5, "\e[201~"])
    assert_equal [[piece * 3, 3.35]], pastes_and_keys(terminal)
  end

  test "an end marker split into two slow reads still ends the paste" do
    terminal = FakeTerminal.new([0, "\e[200~ab\e[2"], [0.05, "01~\e"], [0.1, nil])
    assert_equal [["ab", 0.05], [:esc, 0.15]], pastes_and_keys(terminal)
  end

  test "a paste that stalls between big pieces stays one paste" do
    piece = "123456789"
    terminal = FakeTerminal.new([0, "\e[200~#{piece}"], [30, nil], [0, :wake], [30, piece], [30, :wake], [0, "\e[201~"])
    assert_equal [[piece * 2, 90.0]], pastes_and_keys(terminal, interval: 7)
  end

  test "a paste trickling in a character at a time for seconds stays one paste" do
    chars = ["a", "b", "\n", "\t", "é"] * 30
    terminal = FakeTerminal.new([0, "\e[200~"], *chars.map { |char| [0.03, char] }, [0.03, "\e[201~"])
    assert_equal [[chars.join, 4.53]], pastes_and_keys(terminal)
  end

  test "a paste in small pieces that follow each other slowly stays one paste" do
    terminal = FakeTerminal.new([0, "\e[200~"], *[[0.1, "12345678"]] * 30, [0.1, "\e[201~"])
    assert_equal [["12345678" * 30, 3.1]], pastes_and_keys(terminal)
  end

  test "an unfinished paste puts no deadline on the wait" do
    terminal = FakeTerminal.new([0, "\e[200~"], [0.95, nil], [5, nil])
    run_app(terminal) { view { label "" } }
    assert_equal [Kudamono::Runtime::IDLE] * 4, terminal.timeouts
  end

  test "callbacks run after the keys, the posts and the timers, before the view is built" do
    app = Kudamono.app do
      state n: 0, log: []
      every(1) { state.n += 1 }
      on("k") { state.n += 1 }
      on(change: :n) { |n| state.log << n }
      view do
        state.log << :view
        label state.log.grep(Integer).join
      end
    end.new
    app.post { state.n += 1 }
    terminal = FakeTerminal.new([1, "k"])
    run_instance(app, terminal)
    assert_equal [:view, 1, :view, 2, :view, 3, :view], app.state.log
    assert_include terminal.output.last, "3"
  end

  test "posts made before run trigger callbacks, state set before it does not" do
    app = Kudamono.app do
      state n: 0, log: []
      on(change: :n) { |n, before| state.log << [before, n] }
      view { label "" }
    end.new
    app.state.n = 1
    app.post { state.n = 2 }
    run_instance(app, FakeTerminal.new([0, nil]))
    assert_equal [[1, 2]], app.state.log
  end

  test "an undeclared name in on(change:) raises before the terminal is touched" do
    terminal = FakeTerminal.new
    assert_raise(NoMethodError) do
      run_app(terminal) do
        on(change: :nope) { nil }
        view { label "" }
      end
    end
    assert_nil terminal.state
  end

  test "an error in a callback leaves the terminal restored" do
    terminal = FakeTerminal.new([0, "a"])
    assert_raise_message("boom") do
      run_app(terminal) do
        state a: 0
        on(change: :a) { raise "boom" }
        on("a") { state.a = 1 }
        view { label "" }
      end
    end
    assert_equal :restored, terminal.state
  end

  test "the view is not run again after a timer quits" do
    runs = 0
    screen = start do
      every(1) { quit }
      view do
        runs += 1
        label "x"
      end
    end
    before = runs
    screen.advance(1)
    assert_false screen.running?
    assert_equal before, runs
  end

  test "an app that quit can be run again, keeping its state" do
    app = Kudamono.app do
      state seen: ""
      on("q") { quit }
      on { |key| state.seen += key }
      view { label state.seen }
    end.new
    run_instance(app, FakeTerminal.new([0, "aq"]))
    app.post { state.seen += "dropped" }
    terminal = FakeTerminal.new([0, "bq"])
    run_instance(app, terminal)
    assert_equal "ab", app.state.seen
    assert_equal 1, terminal.timeouts.size
  end

  test "posts queued before a quit are dropped by the next run, and later ones run" do
    app = Kudamono.app do
      state seen: []
      view { label "x" }
    end.new
    app.post { quit }
    app.post { state.seen << "stale" }
    run_instance(app, FakeTerminal.new([0, nil]))
    terminal = FakeTerminal.new([0, posting(app) { state.seen << "fresh" }])
    run_instance(app, terminal)
    assert_equal ["fresh"], app.state.seen
  end

  test "a quit before the first run ends that run, and only that one" do
    app = Kudamono.app do
      state seen: ""
      on { |key| state.seen += key }
      view { label state.seen }
    end.new
    app.quit
    first = FakeTerminal.new([0, "a"])
    run_instance(app, first)
    assert_empty first.timeouts
    run_instance(app, FakeTerminal.new([0, "b"]))
    assert_equal "b", app.state.seen
  end

  test "a run that ended with an error after quit still counts as a run" do
    app = Kudamono.app do
      state seen: ""
      on("x") do
        quit
        raise "boom"
      end
      on { |key| state.seen += key }
      view { label state.seen }
    end.new
    assert_raise_message("boom") { run_instance(app, FakeTerminal.new([0, "x"])) }
    run_instance(app, FakeTerminal.new([0, "a"]))
    assert_equal "a", app.state.seen
  end

  test "posts made after a run has ended are dropped until the app runs again" do
    app = Kudamono.app do
      state seen: []
      view { label "x" }
    end.new
    run_instance(app, FakeTerminal.new)
    app.post { state.seen << "late" }
    assert_equal 0, app.kudamono.posts.size
    run_instance(app, FakeTerminal.new([0, posting(app) { state.seen << "again" }]))
    assert_equal ["again"], app.state.seen
  end

  test "posts made after a run has ended with an error are dropped" do
    app = Kudamono.app { view { raise "boom" } }.new
    assert_raise_message("boom") { run_instance(app, FakeTerminal.new) }
    app.post { nil }
    assert_equal 0, app.kudamono.posts.size
  end


  # Runs an app whose "e" key runs another app, and returns the outer terminal.
  def nesting(*steps, inner_view: -> { label "inner" }, &on_e)
    inner = Kudamono.app { view(&inner_view) }
    terminal = FakeTerminal.new(*steps)
    start_inner = -> { inner.new.run(terminal: FakeTerminal.new, clock: -> { 0.0 }) }
    run_app(terminal) do
      on("e") { instance_exec(start_inner, &on_e) }
      on("q") { quit }
      view { label "outer" }
    end
    terminal
  end

  def assert_resumed_and_repainted(terminal)
    at = terminal.output.index(:resume)
    assert_not_nil at
    assert_include terminal.output[at + 1].to_s, "\e[2J"
  end

  test "an app run from a block leaves the outer one to resume and paint everything" do
    terminal = nesting([0, "e"]) { |start_inner| start_inner.call }
    assert_resumed_and_repainted(terminal)
  end

  test "the outer app resumes when the inner one ends with an exception" do
    terminal = nesting([0, "e"], inner_view: -> { raise "boom" }) do |start_inner|
      start_inner.call
    rescue RuntimeError
      # So that the outer app goes on.
    end
    assert_resumed_and_repainted(terminal)
  end

  test "an outer app that has quit does not resume" do
    terminal = nesting([0, "e"]) do |start_inner|
      quit
      start_inner.call
    end
    assert_not_include terminal.output, :resume
  end

  test "apps run one after the other do not resume each other" do
    first = FakeTerminal.new
    run_app(first) { view { label "a" } }
    run_app(FakeTerminal.new) { view { label "b" } }
    assert_not_include first.output, :resume
  end

  test "a redraw goes back into the terminal's mode, in one write with the paint" do
    terminal = FakeTerminal.new([0, "\f"])
    run_app(terminal) do
      on(:ctrl_l) { redraw }
      view { label "x" }
    end
    assert_equal 2, terminal.output.size
    assert terminal.output.last.start_with?(Kudamono::Terminal::MODE)
  end

  test "a full paint for a new size leaves the terminal's mode alone" do
    terminal = FakeTerminal.new([0, nil, [8, 3]])
    run_app(terminal) { view { label "x" } }
    assert_include terminal.output.last, "\e[2J"
    assert_not_include terminal.output.last, Kudamono::Terminal::MODE
  end

  test "an outer app sets its title again when it resumes" do
    inner = Kudamono.app do
      title "Inner"
      view { label "i" }
    end
    terminal = FakeTerminal.new([0, "e"])
    run_app(terminal) do
      title "Outer"
      on("e") { inner.new.run(terminal: FakeTerminal.new, clock: -> { 0.0 }) }
      view { label "o" }
    end
    assert_equal %w[Outer Outer], terminal.titles
  end

  test "a run whose terminal can't be opened counts as ended, and keeps the posts made before it" do
    app = Kudamono.app do
      state seen: []
      view { label "x" }
    end.new
    closed = FakeTerminal.new
    closed.define_singleton_method(:open) { raise Kudamono::Error, "no TTY" }
    app.post { state.seen << "before" }
    assert_raise(Kudamono::Error) { run_instance(app, closed) }
    app.post { state.seen << "late" }
    assert_equal 1, app.kudamono.posts.size
    run_instance(app, FakeTerminal.new([0, posting(app) { state.seen << "during" }]))
    assert_equal %w[before during], app.state.seen
  end

  test "a redraw reclaims the terminal's raw mode" do
    terminal = FakeTerminal.new([0, "\f"], [0, "a"])
    run_app(terminal) do
      on(:ctrl_l) { redraw }
      view { label "x" }
    end
    assert_equal 1, terminal.reclaims
  end

  test "neither the first paint nor a new size reclaims the terminal" do
    terminal = FakeTerminal.new([0, nil, [8, 3]])
    app = Kudamono.app { view { label "x" } }.new
    app.redraw
    run_instance(app, terminal)
    assert_equal 0, terminal.reclaims
  end

  test "a redraw sets the title again, and the first paint sets it once" do
    terminal = FakeTerminal.new([0, "\f"])
    app = Kudamono.app do
      title "Demo"
      on(:ctrl_l) { redraw }
      view { label "x" }
    end.new
    app.redraw
    run_instance(app, terminal)
    assert_equal %w[Demo Demo], terminal.titles
  end

  test "a redraw of an app without a title sets none" do
    terminal = FakeTerminal.new([0, "\f"])
    run_app(terminal) do
      on(:ctrl_l) { redraw }
      view { label "x" }
    end
    assert_equal [], terminal.titles
  end

  # ESC TAB is Shift+Tab on the Linux console.
  def focus_after(*keys, &extra)
    terminal = FakeTerminal.new(*keys.map { |bytes| [0, bytes] })
    app = run_app(terminal) do
      state pressed: [], caught: []
      class_exec(&extra) if extra
      view do
        button("a") { state.pressed << :a }
        button("b") { state.pressed << :b }
        button("c") { state.pressed << :c }
      end
    end
    app.state
  end

  test "alt+tab moves the focus back like shift+tab" do
    assert_equal [:c], focus_after("\e\t", "\r").pressed
  end

  test "a binding for alt+tab wins over moving the focus" do
    after = focus_after("\e\t", "\r") { on(:alt_tab) { |key| state.caught << key } }
    assert_equal [%i[alt_tab], %i[a]], [after.caught, after.pressed]
  end

  test "alt+tab with nothing to focus reaches the catch-all" do
    terminal = FakeTerminal.new([0, "\e\t"])
    app = run_app(terminal) do
      state caught: []
      on { |key| state.caught << key }
      view { label "x" }
    end
    assert_equal [:alt_tab], app.state.caught
  end

  test "paints are synchronized, after the mode" do
    terminal = FakeTerminal.new([0, "a"], [0, "a"])
    run_app(terminal) do
      state seen: ""
      on("a") { state.seen = "a" }
      view { label state.seen }
    end
    assert_equal 2, terminal.output.size
    assert terminal.output.first.start_with?("#{Kudamono::Terminal::MODE}\e[?2026h\e[0m\e[2J")
    assert terminal.output.all? { |out| out.end_with?("\e[?2026l") }
    assert terminal.output.last.start_with?("\e[?2026h")
  end

  test "writes styles of underlines only to a terminal that has them" do
    [[true, "\e[0;4:3ma"], [false, "\e[0;4ma"]].each do |underlines, written|
      app = Kudamono.app do
        view { label "a", underline: :curly }
        on("q") { quit }
      end
      terminal = FakeTerminal.new([0, "q"])
      terminal.underlines = underlines
      app.run(terminal: terminal)
      assert_include terminal.output.grep(String).join, written
    end
  end

  test "paints only in the colours the terminal shows" do
    terminal = FakeTerminal.new
    terminal.colours = 256
    run_app(terminal) { view { label "x", fg: "#ff0000" } }
    assert_include terminal.output.first, "\e[0;38;5;196mx"
  end

  test "an inline app opens the terminal as such and paints as high as its view" do
    terminal = FakeTerminal.new
    terminal.size.replace([10, 5])
    app = Kudamono.app do
      view do
        label "a"
        label "b"
      end
    end.new
    app.run(terminal: terminal, clock: -> { 0.0 }, inline: true)
    assert_equal({ inline: true }, terminal.modes)
    out = terminal.output.first
    assert out.start_with?("\e[?25l\e[?2004h\e[?2026h\e[0m#{" " * 10}\r\e[J\r\n\e[1A"), out.inspect
    assert_not_match(/\?1049|\e\[2J/, out)
  end

  test "a full-screen app opens the terminal without options" do
    terminal = FakeTerminal.new
    run_app(terminal) { view { label "x" } }
    assert_equal({}, terminal.modes)
  end

  test "Kudamono.run and App.run take inline:" do
    app = Kudamono.app { view { label "x" } }
    [-> (terminal) { app.run(terminal: terminal, inline: true) }].each do |run|
      terminal = FakeTerminal.new
      run.call(terminal)
      assert_equal({ inline: true }, terminal.modes)
    end
  end

  # What the outer terminal gets when an app of one kind runs one of another.
  def outer_output(outer, inner)
    app = Kudamono.app { view { label "inner" } }
    terminal = FakeTerminal.new([0, "e"])
    Kudamono.app do
      on("e") { app.new.run(terminal: FakeTerminal.new, clock: -> { 0.0 }, inline: inner) }
      view { label "outer" }
    end.new.run(terminal: terminal, clock: -> { terminal.now }, inline: outer)
    terminal.output
  end

  test "a full-screen app leaves its screen for an inline one, so that it draws below the prompt" do
    output = outer_output(false, true)
    assert_operator output.index(:left), :<, output.index(:resume)
    [[false, false], [true, true], [true, false]].each do |outer, inner|
      assert_not_include outer_output(outer, inner), :left, [outer, inner].inspect
    end
  end

  test "suspend runs the block without the terminal and returns its value, then paints everything" do
    terminal = FakeTerminal.new([0, "e"])
    app = run_app(terminal) do
      title "Demo"
      state got: nil
      on("e") do
        state.got = suspend do
          :value
        end
      end
      view { label "x" }
    end
    assert_equal :value, app.state.got
    assert_equal %i[given taken], terminal.output[1, 2]
    assert terminal.output[3].start_with?(Kudamono::Terminal::MODE)
    assert_include terminal.output[3], "\e[2J"
    assert_equal %w[Demo Demo], terminal.titles
  end

  test "an error in the block takes the terminal back and paints" do
    terminal = FakeTerminal.new([0, "e"])
    run_app(terminal) do
      on("e") do
        suspend { raise "boom" }
      rescue RuntimeError
        # So that the app goes on.
      end
      view { label "x" }
    end
    assert_equal %i[given taken], terminal.output[1, 2]
    assert_include terminal.output[3], "\e[2J"
  end

  test "without a run or in Testing suspend only runs the block" do
    app = Kudamono.app { view { label "x" } }
    assert_equal 1, app.new.suspend { 1 }
    screen = Kudamono::Testing.start(app)
    assert_equal 2, screen.app.suspend { 2 }
    ran = app.new
    ran.run(terminal: FakeTerminal.new, clock: -> { 0.0 })
    assert_equal 3, ran.suspend { 3 }
  end

  test "suspend takes a symbol block, naming a method of the app, which may be private" do
    app = Kudamono.app do
      state got: nil
      on("e") { state.got = suspend(&:edit) }
      view { label "x" }
      define_method(:edit) { :edited }
      private :edit
    end
    assert_equal :edited, app.new.suspend(&:edit)
    terminal = FakeTerminal.new([0, "e"])
    ran = app.new
    ran.run(terminal: terminal, clock: -> { 0.0 })
    assert_equal :edited, ran.state.got
    assert_equal %i[given taken], terminal.output & %i[given taken]
  end

  test "an ordinary suspend block keeps its own self" do
    app = Kudamono.app { view { label "x" } }.new
    assert_same self, app.suspend { self }
  end

  test "suspend needs a block" do
    app = Kudamono.app { view { label "x" } }.new
    assert_raise(ArgumentError) { app.suspend }
  end

  test "ctrl+z stops the job while the terminal is given back, before any catch-all" do
    terminal = FakeTerminal.new([0, "\x1A"])
    app = run_app(terminal) do
      state caught: []
      on { |key| state.caught << key }
      view { label "x" }
    end
    assert_equal %i[given stopped taken], terminal.output[1, 3]
    assert_equal [], app.state.caught
    assert_include terminal.output[4], "\e[2J"
  end

  test "a binding or the focused widget comes before ctrl+z's default" do
    terminal = FakeTerminal.new([0, "\x1A"])
    app = run_app(terminal) do
      state got: []
      on(:ctrl_z) { |key| state.got << key }
      view { label "x" }
    end
    assert_equal [:ctrl_z], app.state.got
    assert_not_include terminal.output, :stopped
  end

  test "in Testing ctrl+z does nothing, and is still handled" do
    screen = start do
      state caught: []
      on { |key| state.caught << key }
      view { label "x" }
    end
    screen.press(:ctrl_z)
    assert_equal [], screen.state.caught
    assert_true screen.running?
  end

  def osc52(text) = "\e]52;c;#{[text].pack("m0")}\a"

  test "copy goes out right before the paint, the last of a step's only" do
    terminal = FakeTerminal.new([0, "c"], [0, "x"])
    result = :unset
    run_app(terminal) do
      state seen: ""
      on("c") do
        copy "first"
        result = copy("h\u00e9llo\n" * 30)
        state.seen = "c"
      end
      view { label state.seen }
    end
    assert_nil result
    assert_equal osc52("h\u00e9llo\n" * 30), terminal.output[1]
    assert_include terminal.output[2], "c"
    assert_equal 3, terminal.output.size
  end

  test "copy goes out when the same block quits" do
    terminal = FakeTerminal.new([0, "c"])
    run_app(terminal) do
      on("c") do
        copy 42
        quit
      end
      view { label "x" }
    end
    assert_equal osc52("42"), terminal.output.last
  end

  test "copy sends UTF-8, whatever the string is in" do
    terminal = FakeTerminal.new([0, "a"], [0, "b"])
    run_app(terminal) do
      on("a") { copy "\u00e9".encode("UTF-16LE") }
      on("b") { copy "\u00e9".b }
      view { label "x" }
    end
    assert_equal [osc52("\u00e9")] * 2, terminal.output.drop(1)
  end

  test "copy takes text in no usable encoding to be UTF-8" do
    terminal = FakeTerminal.new([0, "a"], [0, "b"])
    run_app(terminal) do
      on("a") { copy "caf\u00e9".b.force_encoding("US-ASCII") }
      on("b") { copy "ab".dup.force_encoding("UTF-7") }
      view { label "x" }
    end
    assert_equal [osc52("caf\u00e9"), osc52("ab")], terminal.output.drop(1)
  end

  test "copy when nothing runs does nothing" do
    app = Kudamono.app { view { label "x" } }.new
    app.copy("before")
    terminal = FakeTerminal.new
    app.run(terminal: terminal, clock: -> { 0.0 })
    assert_equal 1, terminal.output.size
    assert_not_include terminal.output.first, "\e]52"
  end

  test "notifications go out in order before the paint, also when the app has just quit" do
    terminal = FakeTerminal.new([0, "n"], [0, "q"])
    run_app(terminal) do
      state seen: ""
      on("n") do
        notify "one"
        notify "two"
        state.seen = "n"
      end
      on("q") do
        notify "three"
        quit
      end
      view { label state.seen }
    end
    assert_equal [[:notify, "one"], [:notify, "two"]], terminal.output[1, 2]
    assert_include terminal.output[3], "n"
    assert_equal [:notify, "three"], terminal.output.last
  end

  test "a notification made before the run is not sent" do
    app = Kudamono.app { view { label "x" } }.new
    app.notify("before")
    terminal = FakeTerminal.new
    app.run(terminal: terminal, clock: -> { 0.0 })
    assert_equal 1, terminal.output.size
  end

  def focus_modes(&declared)
    terminal = FakeTerminal.new
    app = Kudamono.app { view { label "x" } }
    app.class_eval(&declared) if declared
    Class.new(app).new.run(terminal: terminal, clock: -> { 0.0 })
    terminal.modes
  end

  test "focus reports are asked for only by an app that binds them, or one it inherits from" do
    assert_equal({ focus: true }, focus_modes { on(:focus) { nil } })
    assert_equal({ focus: true }, focus_modes { on(:blur) { nil } })
    assert_equal({}, focus_modes { on("f") { nil } })
    assert_equal({}, focus_modes)
  end

  test "a window report read on its own in a paste is no part of it" do
    terminal = FakeTerminal.new([0, "\e[200~ab"], [0.5, "\e[O"], [0.1, "\e[201~"])
    app = run_app(terminal) do
      state got: []
      on(:blur) { state.got += [:blur] }
      on(:paste) { |text| state.got += [text] }
      view { label "x" }
    end
    assert_equal [:blur, "ab"], app.state.got
  end

  test "a run with colours for a background asks to be told when the scheme changes" do
    terminal = FakeTerminal.new
    run_app(terminal) do
      theme :light, ink: :red
      view { label "x" }
    end
    assert_equal({ scheme: true }, terminal.modes)
  end

  test "the view is drawn again in the new colours, also for a report alone in a paste" do
    terminal = FakeTerminal.new([0, "\e[?997;2n"], [0, "\e[200~ab"], [0.5, "\e[?997;1n"], [0.1, "\e[201~"])
    terminal.background = :dark
    app = run_app(terminal) do
      theme :light, ink: :red
      theme :dark, ink: :green
      state got: []
      on(:paste) { |text| state.got += [text] }
      view { label "a", fg: :ink }
    end
    assert_equal ["ab"], app.state.got
    assert_equal %w[32 31 32], terminal.output.grep(String).join.scan(/\e\[0;(3[12])ma/).flatten
  end

  def reports(terminal) = terminal.output.grep(Array).map(&:last)

  test "progress is told to the terminal with the paint, from the first one on, and not once quit" do
    terminal = FakeTerminal.new([0, "a"], [0, "b"], [0, "q"])
    run_app(terminal) do
      state done: 0.1
      on("a") { state.done = 0.5 }
      on("b") { state.done = nil }
      on("q") do
        state.done = 1
        quit
      end
      view do
        progress state.done
        label "x"
      end
    end
    assert_equal [0.1, 0.5, nil], reports(terminal)
  end

  test "an app that never asks tells the terminal nothing" do
    assert_equal [], reports(run_with)
  end

  def run_with(**options)
    terminal = FakeTerminal.new
    Kudamono.app { view { label "x" } }.new.run(terminal: terminal, clock: -> { 0.0 }, **options)
    terminal
  end

  test "mouse: true opens the terminal with the mouse on, but not inline" do
    assert_equal({ mouse: true }, run_with(mouse: true).modes)
    assert_include run_with(mouse: true).output.first, "\e[?1000h\e[?1006h"
    assert_equal({ inline: true }, run_with(mouse: true, inline: true).modes)
    assert_equal({}, run_with(mouse: false).modes)
  end

  test "an app without a mouse run from one with it has it off" do
    [[true, false, true], [true, true, false], [false, true, false], [false, false, false]].each do |outer, inner, off|
      app = Kudamono.app { view { label "inner" } }
      terminal = FakeTerminal.new([0, "e"])
      Kudamono.app do
        on("e") { app.new.run(terminal: FakeTerminal.new, clock: -> { 0.0 }, mouse: inner) }
        view { label "outer" }
      end.new.run(terminal: terminal, clock: -> { terminal.now }, mouse: outer)
      assert_equal off, terminal.output.include?(:mouse_off), [outer, inner].inspect
    end
  end

  def clickable
    Kudamono.app do
      state got: [], b: ""
      on(:up) { state.got << :up }
      on { |key| state.got << key }
      view do
        button("Go") { state.got << :go }
        input :b
      end
    end.new
  end

  # A left click on the input, one on the button, and a turn of the wheel.
  CLICKS = "\e[<0;1;2M\e[<0;1;1M\e[<0;1;1m\e[<64;1;1M"

  test "the mouse is ignored entirely unless the runtime has it on" do
    terminal = FakeTerminal.new([0, CLICKS], [0, "x"])
    app = clickable.run(terminal: terminal, clock: -> { terminal.now })
    assert_equal ["x"], app.state.got
    assert !app.focused?(:b)
    assert_equal "", app.state.b
  end

  test "with the mouse on, its reports reach the view" do
    terminal = FakeTerminal.new([0, CLICKS])
    app = clickable
    Kudamono::Runtime.new(app, clock: -> { terminal.now }, mouse: true).run(terminal)
    assert_equal %i[go up], app.state.got
  end

  test "a mouse report during a paste doesn't end it" do
    terminal = FakeTerminal.new([0, "\e[200~ab"], [2, "\e[<0;1;1M"], [0, "cd\e[201~"])
    app = Kudamono.app do
      state got: []
      on(:paste) { |text| state.got << text }
      view { button("Go") { state.got << :go } }
    end.new
    Kudamono::Runtime.new(app, clock: -> { terminal.now }, mouse: true).run(terminal)
    assert_equal ["ab\e[<0;1;1Mcd"], app.state.got
  end

  test "a terminal with the keyboard protocol has its mode painted and its keys read so" do
    terminal = FakeTerminal.new([0, "\e[P"])
    terminal.keyboard = true
    app = Kudamono.app do
      state got: []
      on { |key| state.got << key }
      view { label "x" }
    end.new
    app.run(terminal: terminal, clock: -> { terminal.now })
    assert_equal [:f1], app.state.got
    assert_include terminal.output.first, "#{Kudamono::Terminal::MODE}\e[=5u"
  end

  LIGHT = "\e]11;rgb:ffff/ffff/ffff\a"
  DARK = "\e]11;rgb:0000/0000/0000\a"

  # An app whose label "a" is white on a light background and black on a dark one.
  def shaded(builds: [], keys: [], &extra)
    Kudamono.app do
      theme :light, shade: :white
      theme :dark, shade: :black
      on { |key| keys << key }
      on(:paste) { |text| keys << text }
      class_exec(&extra) if extra
      view do
        builds << 1
        label "a", fg: :shade
      end
    end
  end

  def shades(terminal) = terminal.output.grep(String).join.scan(/\e\[0;(3[07])ma/).flatten

  def run_shaded(*steps, background: :dark, **options, &extra)
    terminal = FakeTerminal.new(*steps)
    terminal.background = background
    run_instance(shaded(**options, &extra).new, terminal)
    terminal
  end

  test "an app with colours for a background asks, and starts with what the terminal guesses" do
    terminal = run_shaded(background: :light)
    assert_equal 1, terminal.output.count(:asked)
    assert_equal ["37"], shades(terminal)
  end

  test "an app without colours for a background does not ask" do
    terminal = FakeTerminal.new([0, LIGHT])
    builds = []
    run_app(terminal) do
      theme accent: :cyan
      view { label((builds << 1) && "a") }
    end
    assert_not_include terminal.output, :asked
    assert_equal 1, builds.size
  end

  test "the answer rebuilds the view only when the background changed" do
    builds = []
    keys = []
    terminal = run_shaded([0, DARK], [0, LIGHT], [0, LIGHT], builds: builds, keys: keys)
    assert_equal 2, builds.size
    assert_equal %w[30 37], shades(terminal)
    assert_equal 3, terminal.output.count(:answered)
    assert_empty keys
  end

  test "the terminal hears of an answer that comes after the app has quit" do
    terminal = run_shaded([0, "q#{LIGHT}"]) { on("q") { quit } }
    assert_include terminal.output, :answered
  end

  test "an answer does not end a paste or become part of it" do
    keys = []
    terminal = run_shaded([0, "\e[200~ab"], [5, LIGHT], [5, "cd\e[201~"], keys: keys)
    assert_equal ["abcd"], keys
    assert_equal "37", shades(terminal).last
  end

  test "an app run from another has its own theme and learns the background itself" do
    inner = shaded
    terminal = FakeTerminal.new([0, LIGHT], [0, "e"])
    terminal.background = :dark
    second = FakeTerminal.new
    second.background = :light
    outer = shaded { on("e") { inner.new.run(terminal: second, clock: -> { 0.0 }) } }
    run_instance(outer.new, terminal)
    assert_equal ["37"], shades(second)
  end

  test "the background is asked for again once the terminal is taken back after suspend" do
    terminal = run_shaded([0, "e"], [0, LIGHT]) { on("e") { suspend { nil } } }
    assert_equal %i[asked given taken asked answered], terminal.output.grep(Symbol)
    assert_equal %w[30 30 37], shades(terminal)
  end

  test "the background is asked for again after a stop by Ctrl+Z" do
    omit "no job control" unless Signal.list.key?("TSTP")
    terminal = run_shaded([0, :ctrl_z.then { "\x1a" }])
    assert_equal %i[asked given stopped taken asked], terminal.output.grep(Symbol)
  end

  test "the background is asked for again after another app has had the terminal" do
    inner = Kudamono.app { view { label "inner" } }
    terminal = run_shaded([0, "e"]) { on("e") { inner.new.run(terminal: FakeTerminal.new, clock: -> { 0.0 }) } }
    assert_equal %i[asked resume asked], terminal.output.grep(Symbol)
  end

  test "an app without colours for a background asks nothing after suspend or another run" do
    inner = Kudamono.app { view { label "inner" } }
    terminal = FakeTerminal.new([0, "e"])
    run_app(terminal) do
      on("e") do
        suspend { nil }
        inner.new.run(terminal: FakeTerminal.new, clock: -> { 0.0 })
      end
      view { label "x" }
    end
    assert_not_include terminal.output, :asked
  end

  test "mouse: :hover opens the terminal with all motion, and other values are refused" do
    assert_equal({ mouse: :hover }, run_with(mouse: :hover).modes)
    assert_include run_with(mouse: :hover).output.first, "\e[?1003h"
    assert_equal({ inline: true }, run_with(mouse: :hover, inline: true).modes)
    assert_equal({}, run_with(mouse: nil).modes)
    [:all, 1, "hover"].each do |mouse|
      error = assert_raise(ArgumentError) { run_with(mouse: mouse, inline: true) }
      assert_equal "mouse needs true, false or :hover, not #{mouse.inspect}", error.message
    end
  end

  test "a run inside another with another mouse mode has the outer one's off" do
    [[:hover, true, true], [true, :hover, true], [:hover, :hover, false], [false, :hover, false]].each do |outer, inner, off|
      app = Kudamono.app { view { label "inner" } }
      terminal = FakeTerminal.new([0, "e"])
      Kudamono.app do
        on("e") { app.new.run(terminal: FakeTerminal.new, clock: -> { 0.0 }, mouse: inner) }
        view { label "outer" }
      end.new.run(terminal: terminal, clock: -> { terminal.now }, mouse: outer)
      assert_equal off, terminal.output.include?(:mouse_off), [outer, inner].inspect
    end
  end

  # An app that counts its builds and notes what reaches it.
  def watched
    Kudamono.app do
      state got: []
      on { |key| state.got << key }
      view do
        state.got << :built
        horizontal(keys: { drag: ->(x, y) { state.got << [:drag, x, y] } }) { label "Go", width: 10 }
      end
    end.new
  end

  def follow(app, mouse, *reads)
    terminal = FakeTerminal.new(*reads.map { |bytes| [0, bytes] })
    Kudamono::Runtime.new(app, clock: -> { terminal.now }, mouse: mouse).run(terminal)
    terminal
  end

  def move(x, y = 0) = "\e[<35;#{x + 1};#{y + 1}M"
  def drag_to(x) = "\e[<32;#{x + 1};1M"

  # A named button takes the focus, so the view of this one is built twice to begin with.
  def hovering(mouse, *reads)
    app = Kudamono.app do
      state seen: []
      view do
        state.seen << hovered?(:go)
        button("Go", name: :go) { nil }
      end
    end.new
    follow(app, mouse, *reads)
    app.state.seen
  end

  test "a move builds the view again only when what is hovered changes" do
    app = watched
    terminal = follow(app, :hover, move(8), move(9), move(9))
    assert_equal [:built], app.state.got
    assert_equal 1, terminal.output.size

    assert_equal [false, false, true, false], hovering(:hover, move(0), move(1), move(2), move(3), move(0, 1))
  end

  test "moves are ignored unless the mouse follows them" do
    assert_equal [false, false], hovering(true, move(0))
  end

  test "a click or a drag leaves nothing hovered unless the mouse follows moves" do
    app = Kudamono.app do
      state seen: []
      view do
        state.seen << [hovered?(:go), hovered?(nil)]
        button("Go", name: :go) { state.seen << :clicked }
      end
    end.new
    follow(app, true, "\e[<0;1;1M", drag_to(2))
    assert_include app.state.seen, :clicked
    assert_equal [[false, true]], (app.state.seen - [:clicked]).uniq
    assert_false app.hovered?(:go)
  end

  test "of the moves or drags read together only the last one counts" do
    app = watched
    follow(app, :hover, "\e[<0;1;1M", drag_to(2) + drag_to(3) + drag_to(5), drag_to(6))
    assert_equal [[:drag, 5, 0], [:drag, 6, 0]], app.state.got.grep(Array)

    assert_equal [false, false, true], hovering(:hover, move(0) + move(0, 1), move(1))
  end

  test "drags and moves never reach the bindings or the catch-all" do
    app = watched
    follow(app, :hover, move(0), "\e[<0;9;2M", drag_to(2))
    assert_empty app.state.got - [:built]
    app = watched
    follow(app, false, move(0), drag_to(2))
    assert_equal [:built], app.state.got
  end

  test "motion reports during a paste don't end it" do
    terminal = FakeTerminal.new([0, "\e[200~ab"], [2, move(0)], [2, drag_to(0)], [0, "cd\e[201~"])
    app = Kudamono.app do
      state got: []
      on(:paste) { |text| state.got << text }
      view { label "x" }
    end.new
    Kudamono::Runtime.new(app, clock: -> { terminal.now }, mouse: :hover).run(terminal)
    assert_equal ["ab#{move(0)}#{drag_to(0)}cd"], app.state.got
  end

  test "nothing is hovered when an app is run again" do
    app = Kudamono.app { view { button("Go", name: :go) { quit } } }.new
    follow(app, :hover, move(0), "\e[<0;1;1M")
    assert_true app.hovered?(:go)
    follow(app, :hover)
    assert_false app.hovered?(:go)
  end

  test "delayed blocks pending when a run ends are dropped, and after works in the next" do
    app = Kudamono.app do
      state log: []
      on("a") { after(0.05) { state.log += [:first] } }
      on("b") do
        after(0) do
          state.log += [:second]
          quit
        end
      end
      on("q") { quit }
      view { label "" }
    end.new
    terminal = FakeTerminal.new([0, "aq"])
    app.run(terminal: terminal, clock: -> { terminal.now })
    terminal = FakeTerminal.new([1, "b"], [0, nil])
    app.run(terminal: terminal, clock: -> { terminal.now })
    assert_equal [:second], app.state.log
  end
end

class RuntimeSayTest < AppTestCase
  def inline_app(&extra)
    app = Kudamono.app do
      on("s") { say "one", fg: :red }
      on("q") do
        say "bye"
        quit
      end
      view { label "live" }
    end
    app.class_eval(&extra) if extra
    app.new
  end

  # What the screen is left with, as Terminal would erase the region on leaving.
  def run_inline(app, *steps)
    terminal = RuntimeTest::FakeTerminal.new(*steps)
    app.run(terminal: terminal, clock: -> { terminal.now }, inline: true)
    [terminal, ScreenEmulator.new(10, 6).feed(terminal.output.grep(String).join)]
  end

  test "what is said goes above the region, before the quit that follows too" do
    terminal, shown = run_inline(inline_app, [0, "s"], [0, "s"], [0, "q"])
    assert_equal %w[one one bye], shown.history
    assert_include terminal.output.join, "\e[0;31mone\e[0m\r\n"
  end

  test "colours are what the terminal shows" do
    terminal = RuntimeTest::FakeTerminal.new([0, "sq"])
    terminal.colours = :none
    inline_app.run(terminal: terminal, inline: true)
    assert_not_include terminal.output.join, "31m"
  end

  test "said before the run is printed with the first paint, also when quit at once" do
    app = inline_app
    app.say "early"
    assert_equal ["early", "live"], run_inline(app)[1].history

    app = inline_app
    app.say "early"
    app.quit
    assert_equal ["early"], run_inline(app)[1].history
  end

  test "said during suspend waits for the next paint" do
    app = inline_app do
      on("v") do
        suspend { say "given" }
      end
    end
    terminal, shown = run_inline(app, [0, "v"], [0, "q"])
    taken = terminal.output.index(:taken)
    assert_not_include terminal.output[0...taken].grep(String).join, "given"
    assert_equal %w[given bye], shown.history
  end

  test "said before quit after a suspend starts on a fresh row" do
    app = inline_app do
      on("v") do
        suspend { nil }
        say "done"
        quit
      end
    end
    terminal, = run_inline(app, [0, "v"])
    assert_include terminal.output.grep(String).last, "#{" " * 10}\r\e[J"
  end

  test "what is said between two runs is printed by the next, quit or not" do
    [[], [[0, "q"]]].each do |first|
      app = inline_app
      run_inline(app, *first)
      app.say "between"
      assert_equal ["between", "live"], run_inline(app)[1].history
      assert_equal ["live"], run_inline(app)[1].history.grep(/live|between/)
    end
  end

  test "what is said between two runs makes a next run that isn't inline say so" do
    app = inline_app
    run_inline(app)
    app.say "between"
    terminal = RuntimeTest::FakeTerminal.new
    assert_raise_message("say needs an inline app: run(inline: true)") { app.run(terminal: terminal) }
    assert_nil terminal.state
  end

  test "what is said after quit, before its run has ended, is dropped" do
    app = inline_app do
      on("x") do
        quit
        say "late"
      end
    end
    assert_not_include run_inline(app, [0, "x"])[1].history, "late"
    assert_equal ["live"], run_inline(app)[1].history.grep(/live|late/)
  end

  test "an app that isn't inline says so when it starts, without opening the terminal" do
    app = inline_app
    app.say "early"
    terminal = RuntimeTest::FakeTerminal.new
    assert_raise_message("say needs an inline app: run(inline: true)") { app.run(terminal: terminal) }
    assert_nil terminal.state
  end

  def inked
    Kudamono.app do
      theme :light, ink: :black
      theme :dark, ink: :white
      state word: "then"
      on("q") { quit }
      view { label "live", fg: :ink }
    end.new
  end

  # The SGR colour of each of `words` as printed by a run on that background.
  def inks(app, background, *words)
    terminal = RuntimeTest::FakeTerminal.new([0, "q"])
    terminal.background = background
    app.run(terminal: terminal, clock: -> { terminal.now }, inline: true)
    output = terminal.output.grep(String).join
    words.map { |word| output[/\e\[0;(\d+)m#{word}/, 1] }
  end

  test "what is said before run has the colours of the terminal's background" do
    { light: "30", dark: "37" }.each do |background, ink|
      app = inked
      app.say "pre", fg: :ink
      assert_equal [ink, ink], inks(app, background, "pre", "live"), background.to_s
    end
  end

  test "a say block before run keeps the state of then and has the terminal's colours" do
    app = inked
    app.say do
      label state.word, fg: :ink
      draw(height: 1) { |area| area.write(0, 0, "drawn", fg: :ink) }
    end
    app.state.word = "now"
    assert_equal ["30", "30", nil], inks(app, :light, "then", "drawn", "now")
  end

  test "what is said between two runs has the colours of the run that prints it" do
    app = inked
    inks(app, :dark)
    app.say "pre", fg: :ink
    assert_equal ["30"], inks(app, :light, "pre")
    app.say "pre", fg: :ink
    assert_equal ["37"], inks(app, :dark, "pre")
  end

  test "a say before run that raises does so at once and leaves the colours as they were" do
    app = inked
    assert_raise_message("unknown colour :nope") { app.say "x", fg: :nope }
    assert_raise_message("boom") { app.say { raise "boom" } }
    assert_equal :dark, app.kudamono.background
    assert_equal({ fg: :white }, app.kudamono.themed(fg: :ink))
  end

  test "an app run from inside another keeps what it says to itself" do
    inner = inline_app
    outer = inline_app do
      on("e") do
        say "outer"
        inner.run(terminal: RuntimeTest::FakeTerminal.new([0, "q"]), inline: true)
      end
    end
    assert_equal %w[outer bye], run_inline(outer, [0, "e"], [0, "q"])[1].history
  end
end

class RuntimeCursorTest < AppTestCase
  SHOW = "\e[?25h"
  HIDE = "\e[?25l"

  def writes(*steps, inline: false, &block)
    terminal = RuntimeTest::FakeTerminal.new(*steps)
    app = Kudamono.app(&block)
    app.new.run(terminal: terminal, clock: -> { terminal.now }, inline: inline)
    terminal.output.grep(String)
  end

  FIELD = proc do
    state name: ""
    on(:ctrl_t) { suspend { nil } }
    view do
      input :name
      button("ok") {}
    end
  end

  test "a full-screen run shows the terminal's cursor in the focused input, and hides it elsewhere" do
    first, typed, left = writes([0, "a"], [0, "\t"], &FIELD)
    assert first.end_with?("\e[1;1H#{SHOW}\e[?2026l"), first.inspect
    assert typed.start_with?("\e[?2026h#{HIDE}"), typed.inspect
    assert typed.end_with?("\e[1;2H#{SHOW}\e[?2026l"), typed.inspect
    assert_include left, HIDE
    assert_not_include left, SHOW
  end

  test "it is shown again after suspend, by a paint that begins with the mode" do
    _, again = writes([0, "\x14"], &FIELD)
    assert again.index(HIDE) < again.index(SHOW), again.inspect
  end

  test "an inline run keeps drawing its own" do
    out = writes([0, "a"], inline: true, &FIELD).join
    assert_not_include out, SHOW
    assert_include out, "\e[0;7m"
  end
end
