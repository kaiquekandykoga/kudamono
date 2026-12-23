# frozen_string_literal: true

require "app_helper"

class DelayTest < AppTestCase
  def logger(&extra)
    app = Kudamono.app do
      state log: [], label: ""
      view { label state.log.join(",") }
    end
    app.class_eval(&extra) if extra
    app
  end

  test "after runs its block once, when the time has passed, and draws" do
    ui = start(logger)
    ui.app.after(2) { state.log += [:ran] }
    assert_equal [], ui.advance(1.9).state.log
    assert_equal "ran", ui.advance(0.1).to_s.strip
    assert_equal [:ran], ui.advance(10).state.log
  end

  test "cancel stops it, and does no harm twice or afterwards" do
    ui = start(logger)
    cancelled = ui.app.after(1) { state.log += [:cancelled] }
    ran = ui.app.after(1) { state.log += [:ran] }
    2.times { cancelled.cancel }
    ui.advance(1)
    ran.cancel
    assert_equal [:ran], ui.state.log
  end

  test "it debounces" do
    app = logger do
      on do |key|
        @search&.cancel
        @search = after(0.3) { state.log += [key] }
      end
    end
    ui = start(app).press("a").advance(0.2).press("b").advance(0.2)
    assert_equal [], ui.state.log
    assert_equal ["b"], ui.advance(0.1).state.log
  end

  test "they run by due time, then by creation, in order with every" do
    ui = start(logger { every(0.2) { state.log += [:every] } })
    ui.app.after(0.5) { state.log += [:late] }
    ui.app.after(0.1) { state.log += [:early] }
    ui.app.after(0.5) { state.log += [:later] }
    ui.advance(0.6)
    assert_equal %i[early every every late later every], ui.state.log
  end

  test "an after block may call after again, also with no delay" do
    ui = start(logger)
    ui.app.after(1) do
      state.log += [1]
      after(0) { state.log += [2] }
      after(1) { state.log += [3] }
    end
    assert_equal [1, 2], ui.advance(1).state.log
    assert_equal [1, 2, 3], ui.advance(1).state.log
  end

  test "quit in one stops the rest, and calls after quit are dropped" do
    ui = start(logger)
    ui.app.after(1) { quit }
    ui.app.after(1) { state.log += [:same_time] }
    ui.app.after(2) { state.log += [:later] }
    ui.advance(3)
    ui.app.after(0) { state.log += [:dropped] }.cancel
    ui.advance(1)
    assert_equal [], ui.state.log
  end

  test "it needs a block and a number of seconds of 0 or more" do
    app = logger.new
    [-1, Float::NAN, Float::INFINITY, nil, "1", Complex(1, 1)].each do |seconds|
      assert_raise(ArgumentError, seconds.inspect) { app.after(seconds) { nil } }
    end
    assert_raise_message("after needs a block") { app.after(1) }
  end

  test "it can't be used inside view" do
    app = Kudamono.app { view { after(1) { nil } } }
    assert_raise_message("after can't be used inside view") { start(app) }
  end

  test "before the run, the time counts from its start" do
    app = logger.new
    app.after(1) { state.log += [:ran] }
    now = 100.0
    runtime = Kudamono::Runtime.new(app, clock: -> { now })
    runtime.resize(10, 2)
    assert_equal 101.0, runtime.next_due
    now = 101.0
    assert_true runtime.tick
    assert_equal [:ran], app.state.log
    assert_nil runtime.next_due
  end

  test "a cancelled one does not wake the loop" do
    ui = start(logger)
    runtime = Kudamono::Runtime.new(ui.app, clock: -> { 0.0 })
    ui.app.after(0.01) { nil }.cancel
    assert_nil runtime.next_due
  end
end
