# frozen_string_literal: true

require "app_helper"

class RuntimeTest < AppTestCase
  # Plays back a script: each step is [seconds that pass, bytes read, new size].
  class FakeTerminal
    attr_reader :output, :titles, :timeouts, :size, :now

    def initialize(*steps)
      @steps = steps
      @output = []
      @titles = []
      @timeouts = []
      @size = [10, 2]
      @now = 0.0
    end

    def open = yield
    def write(data) = @output << data
    def title=(title)
      @titles << title
    end

    def read(timeout)
      @timeouts << timeout
      seconds, bytes, size = @steps.shift || [0, :eof]
      @now += seconds
      @size = size if size
      bytes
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
end
