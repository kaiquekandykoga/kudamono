# frozen_string_literal: true

require "app_helper"

class AppTest < AppTestCase
  test "the view draws state and helper methods" do
    screen = start do
      state name: "Kai"
      def greeting = "hi #{state.name}"
      view { label greeting }
    end
    assert_equal "hi Kai", screen.to_s.rstrip
  end

  test "helpers can call widget words, and containers nest" do
    screen = start(width: 12, height: 4) do
      def card(title) = vertical(title: title) { horizontal(gap: 1) { yield } }
      view do
        card("c") do
          label "a"
          label "", grow: 1
          label "z"
        end
        label "██"
      end
    end
    assert_equal "┌ c ───────┐\n│a        z│\n└──────────┘\n██", screen.to_s
  end

  test "widget words outside the view raise" do
    screen = start do
      on("x") { label "no" }
      view { label "" }
    end
    error = assert_raise(Kudamono::Error) { screen.press("x") }
    assert_match(/view/, error.message)
  end

  test "an app without a view raises" do
    error = assert_raise(Kudamono::Error) { start { title "x" } }
    assert_match(/view/, error.message)
  end

  test "bindings take several keys and receive the key" do
    screen = start do
      state seen: []
      on("a", :up) { |key| state.seen << key }
      on { |key| state.seen << [:other, key] }
      view { label state.seen.size }
    end
    screen.press("a", :up, "z")
    assert_equal ["a", :up, [:other, "z"]], screen.state.seen
    assert_equal "3", screen.to_s.rstrip
  end

  test "ctrl_c quits unless bound, and keys after quit are ignored" do
    screen = start do
      state count: 0
      on("q") { quit }
      on("+") { state.count += 1 }
      view { label "x" }
    end
    screen.press("+", "q", "+")
    assert_false screen.running?
    assert_equal 1, screen.state.count

    screen = start { view { label "x" } }
    screen.press(:ctrl_c)
    assert_false screen.running?

    screen = start do
      on(:ctrl_c) { nil }
      view { label "x" }
    end
    screen.press(:ctrl_c)
    assert_true screen.running?
  end

  test "the focused widget comes before bindings" do
    screen = start do
      state draft: "", quits: 0
      on("q", :ctrl_d) { state.quits += 1 }
      view { input :draft }
    end
    screen.press("q", :ctrl_d)
    assert_equal ["q", 1], [screen.state.draft, screen.state.quits]
  end

  test "tab and shift_tab move focus, starting at the first" do
    screen = start do
      state a: "", b: ""
      view do
        input :a
        input :b
        label focused?(:a) ? "A" : "B"
      end
    end
    assert_equal "A", screen.to_s.split("\n").last
    screen.press("1", :tab, "2", :tab, "3", :shift_tab, "4")
    assert_equal ["13", "24"], [screen.state.a, screen.state.b]
  end

  test "tab reaches the catch-all when nothing can take focus" do
    screen = start do
      state last: nil
      on { |key| state.last = key }
      view { label "x" }
    end
    screen.press(:tab)
    assert_equal :tab, screen.state.last
  end

  test "focus can name a widget that appears in the next render, or blur" do
    screen = start do
      state a: "", b: "", open: false
      on(:f1) do
        state.open = true
        focus :b
      end
      on(:f2) { focus nil }
      on(:f3) { focus :a }
      view do
        input :a
        input :b if state.open
      end
    end
    screen.press(:f1, "x")
    assert_equal "x", screen.state.b
    screen.press(:f2, "y")
    assert_equal ["", "x"], [screen.state.a, screen.state.b]
    screen.press(:tab, "1", :f2, :f3, "2")
    assert_equal "12", screen.state.a
  end

  test "focus returns to the first widget when the focused one disappears" do
    screen = start do
      state a: "", b: "", open: true
      on(:f1) { state.open = false }
      view do
        input :a
        input :b if state.open
      end
    end
    screen.press(:tab, :f1, "x")
    assert_equal "x", screen.state.a
  end

  test "button and input blocks run on the app" do
    screen = start do
      state draft: "", items: ["one"], picked: nil
      view do
        input(:draft) do |value|
          state.items << value
          state.draft = ""
        end
        button("pick") { state.picked = state.items.last }
      end
    end
    screen.type("two")
    screen.press(:enter, :tab, :enter)
    assert_equal "two", screen.state.picked
  end

  test "class definitions inherit without leaking back" do
    parent = Class.new(Kudamono::App) do
      title "P"
      state a: 1
      on("p") { state.a += 1 }
      view { label "a=#{state.a}" }
    end
    child = Class.new(parent) do
      title "C"
      state b: 2
      on("c") { state.b += 1 }
      every(1) { state.b += 10 }
    end

    screen = start(child)
    screen.press("p", "c")
    screen.advance(1)
    assert_equal [2, 13], [screen.state.a, screen.state.b]
    assert_equal "a=2", screen.to_s.rstrip
    assert_equal ["P", "C"], [parent.title, child.title]
    assert_raise(NoMethodError) { start(parent).state.b }
    assert_equal [["p"], 0], [parent.bindings.keys, parent.timers.size]
  end

  test "user helpers may use any everyday name" do
    screen = start do
      state n: 0
      def add = state.n += 1
      def render = "r"
      def dispatch = "d"
      def refresh = add
      on("a") { refresh }
      view { label "#{render}#{dispatch}#{state.n}" }
    end
    screen.press("a")
    assert_equal "rd1", screen.to_s.rstrip
  end

  test "Kudamono.run defines and runs in one go" do
    error = assert_raise(Kudamono::Error) { Kudamono.run { title "no view" } }
    assert_match(/view/, error.message)
  end

  test "screen is the size of the screen in cells" do
    ui = start(width: 12, height: 3) { view { label "#{screen.width}x#{screen.height}" } }
    assert_equal "12x3", ui.to_s.rstrip
  end

  test "screen raises before the app runs" do
    app = Kudamono.app { view { label "x" } }.new
    error = assert_raise(Kudamono::Error) { app.screen }
    assert_match(/size.*run/, error.message)
  end

  test "screen works in helpers and in key, timer and button blocks" do
    ui = start(width: 12, height: 3) do
      state seen: []
      def size = [screen.width, screen.height]
      on("k") { state.seen << [:key, *size] }
      every(1) { state.seen << [:timer, screen.width] }
      view { button("b") { state.seen << [:button, screen.height] } }
    end
    ui.press("k", :enter)
    ui.advance(1)
    assert_equal [[:key, 12, 3], [:button, 3], [:timer, 12]], ui.state.seen
  end

  test "an app may have its own helper called screen" do
    ui = start(width: 8, height: 1) do
      def screen = "mine"
      view { label screen }
    end
    ui.resize(10, 1)
    assert_equal "mine", ui.to_s.rstrip
  end

  test "post needs a block" do
    app = Kudamono.app { view { label "x" } }.new
    assert_raise(ArgumentError) { app.post }
  end

  test "post returns nil" do
    app = Kudamono.app { view { label "x" } }.new
    assert_nil app.post { nil }
  end

  test "posts made after quitting are dropped, so they don't pile up" do
    app = Kudamono.app { view { label "x" } }.new
    app.quit
    assert_nil app.post { nil }
    assert_equal 0, app.kudamono.posts.size
  end

  # Another thread must never be the one to build what post needs.
  test "an app has what post needs as soon as it is made" do
    app = Kudamono.app { view { label "x" } }.new.freeze
    assert_nothing_raised { app.post { nil } }
  end

  test "post works from a signal handler before run" do
    ui = start do
      state seen: false
      view { label "x" }
    end
    app = ui.app
    previous = Signal.trap("USR2") { app.post { state.seen = true } }
    begin
      Process.kill("USR2", Process.pid)
    ensure
      Signal.trap("USR2", previous)
    end
    ui.deliver
    assert_true ui.state.seen
  end

  test "a subclass initialize may use state without calling super" do
    app = Class.new(Kudamono::App) do
      state name: "a"
      view { label state.name }

      def initialize
        state.name = "b"
      end
    end
    assert_equal "b", start(app).to_s.rstrip
  end

  test "on(:paste) gets the text of a paste that no widget took, with the app as self" do
    ui = start(width: 20, height: 2) do
      state seen: []
      on(:paste) { |text| state.seen << [self.class, text] }
      on { |key| state.seen << key }
      view do
        button("b") { state.seen << :pressed }
        label state.seen.size
      end
    end
    ui.paste("quit\n")
    assert_equal [[ui.app.class, "quit\n"]], ui.state.seen
    assert_equal "1", ui.to_s.lines.last.rstrip
  end

  test "a focused input takes a paste before on(:paste)" do
    ui = start do
      state text: "", pasted: []
      on(:paste) { |text| state.pasted << text }
      view { input :text }
    end
    ui.paste("in")
    assert_equal ["in", []], [ui.state.text, ui.state.pasted]
  end

  test "a paste nobody takes is dropped, never reaching the catch-all" do
    ui = start do
      state seen: []
      on("q") { quit }
      on { |key| state.seen << key }
      view { label "" }
    end
    ui.paste("q")
    assert_true ui.running?
    assert_equal [], ui.state.seen
  end

  test "control characters in a paste never reach the screen" do
    ui = start(width: 20, height: 2) do
      state typed: "", pasted: ""
      on(:paste) { |text| state.pasted = text }
      view do
        input :typed
        label state.pasted
      end
    end
    ui.paste("a\e[31mb")
    ui.app.focus(nil)
    ui.press(:f1) # so that the view is built without focus
    ui.paste("a\e[31mb")
    assert_equal "a\e[31mb", ui.state.pasted
    assert_equal ["a[31mb", "a[31mb"], ui.to_s.lines.map(&:rstrip)
  end
end
