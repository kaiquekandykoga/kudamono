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
    assert_equal ["ab", "ab"], ui.to_s.lines.map(&:rstrip)
  end

  test "overlay is a view word taking layout options" do
    screen = start(width: 10, height: 3) do
      view do
        overlay grow: 1, valign: :top, align: :right do
          label "under"
          label "top"
        end
      end
    end
    assert_equal "under  top\n\n", screen.to_s
  end

  # An input under a dialog that F1 opens and F2 closes, and a toast on top (F3).
  def dialog_app
    start(width: 30, height: 9) do
      state draft: "", other: "", open: false, toast: false, pressed: []
      on(:f1) { state.open = true }
      on(:f2) { state.open = false }
      on(:f3) { state.toast = !state.toast }
      view do
        overlay grow: 1 do
          vertical(grow: 1) do
            input :draft
            input :other
          end
          if state.open
            vertical title: "Sure?" do
              button("Yes", name: :yes) { state.pressed << :yes }
              button("No", name: :no) { state.pressed << :no }
            end
          end
          label "toast" if state.toast
        end
      end
    end
  end

  def focused(screen) = %i[draft other yes no deeper a b].select { |name| screen.app.focused?(name) }

  test "only the topmost layer with something to focus can have focus" do
    screen = dialog_app
    screen.press(:f1)
    assert_equal [:yes], focused(screen)
    screen.press(:tab, :tab)
    assert_equal [:yes], focused(screen)
    screen.press(:shift_tab, :enter)
    screen.type("x")
    assert_equal [[:no], ""], [screen.state.pressed, screen.state.draft]
  end

  test "a layer with nothing to focus takes none away from below" do
    screen = dialog_app
    screen.press(:f3)
    screen.type("x")
    assert_equal "x", screen.state.draft
    screen.press(:f1, :enter)
    assert_equal [:yes], screen.state.pressed
  end

  test "focus returns to the widget that had it before a layer covered it" do
    screen = dialog_app
    screen.press(:tab, :f1, :f2)
    assert_equal [:other], focused(screen)
    screen.type("y")
    assert_equal "y", screen.state.other
  end

  # Dialogs opened one over another, each with two buttons, inside nested layouts.
  def stacked_app
    start(width: 30, height: 12) do
      state depth: 0, draft: "", other: ""
      on(:f1) { state.depth += 1 }
      on(:f2) { state.depth -= 1 }
      on(:f3) do
        state.depth = 0
        focus :draft
      end
      on(:f4) { focus :other }
      on(:f5) { focus nil }
      view do
        vertical do
          overlay grow: 1 do
            overlay grow: 1 do
              vertical grow: 1 do
                input :draft
                input :other
              end
              horizontal { [button("a", name: :a) {}, button("b", name: :b) {}] } if state.depth > 0
            end
            horizontal { button("deeper", name: :deeper) {} } if state.depth > 1
          end
        end
      end
    end
  end

  test "nested overlays return focus step by step" do
    screen = stacked_app
    screen.press(:tab, :f1, :tab)
    assert_equal [:b], focused(screen)
    screen.press(:f1)
    assert_equal [:deeper], focused(screen)
    screen.press(:f2)
    assert_equal [:b], focused(screen)
    screen.press(:f2)
    assert_equal [:other], focused(screen)
  end

  test "a focus asked for in the event that closes a layer wins over the remembered one" do
    screen = stacked_app
    screen.press(:tab, :f1, :f3)
    assert_equal [:draft], focused(screen)
    screen.press(:f1, :f2)
    assert_equal [:draft], focused(screen)
  end

  test "focusing a covered widget takes effect when it is uncovered" do
    screen = stacked_app
    screen.press(:f1, :f4)
    assert_equal [:a], focused(screen)
    screen.press(:f2)
    assert_equal [:other], focused(screen)
  end

  test "bindings still fire under a layer, and tab enters the top layer after a blur" do
    screen = stacked_app
    screen.press(:f1, :f5)
    assert_equal [], focused(screen)
    screen.press(:tab)
    assert_equal [:a], focused(screen)
    screen.press(:f4, :f1)
    assert_equal 2, screen.state.depth
  end

  test "a remembered widget that has gone is forgotten" do
    screen = start do
      state gone: false, open: false, draft: "", other: ""
      on(:f1) { state.open = !state.open }
      on(:f2) { state.gone = true }
      view do
        overlay grow: 1 do
          vertical do
            input :draft
            input :other unless state.gone
          end
          button("a", name: :a) {} if state.open
        end
      end
    end
    screen.press(:tab, :f1, :f2, :f1)
    assert_equal [:draft], focused(screen)
    assert_empty screen.app.kudamono.covered
  end

  test "focused? is right in the build that closes a layer" do
    screen = start(width: 10, height: 3) do
      state open: false, a: "", b: ""
      on(:f1) { state.open = !state.open }
      view do
        label focused?(:b) ? "on b" : "off"
        overlay do
          vertical { [input(:a), input(:b)] }
          button("x", name: :x) {} if state.open
        end
      end
    end
    screen.press(:tab, :f1)
    assert_match(/\Aoff/, screen.to_s)
    screen.press(:f1)
    assert_match(/\Aon b/, screen.to_s)
  end

  test "every needs a block" do
    assert_raise_message("every needs a block") { Kudamono.app { every(1) } }
  end

  test "focused?(nil) answers whether nothing has focus" do
    screen = start do
      state a: ""
      view { input :a }
    end
    assert_false screen.app.focused?(nil)
    screen.app.focus(nil)
    assert_true screen.app.focused?(nil)
  end

  test "bindings take an array of keys, and an empty one binds nothing" do
    screen = start do
      state got: []
      on(%w[a b]) { |key| state.got << key }
      on([]) { state.got << :never }
      view { label "" }
    end
    screen.press("a", "b", "c")
    assert_equal %w[a b], screen.state.got
  end

  # Three inputs, the last of which F2 removes.
  def three_inputs
    start do
      state a: "", b: "", c: "", open: true
      on(:f1) { focus :nope }
      on(:f2) { state.open = false }
      on(:f3) do
        focus :nope
        focus :gone
      end
      view do
        input :a
        input :b
        input :c if state.open
      end
    end
  end

  test "a focus on a name that isn't in the view leaves the focus where it was" do
    screen = three_inputs.press(:tab, :f1, "x", :f3, "y")
    assert_equal ["", "xy", ""], [screen.state.a, screen.state.b, screen.state.c]
  end

  test "the focus before an old request is forgotten" do
    screen = three_inputs.press(:tab, :f1, :tab, :f2, "x")
    assert_equal "x", screen.state.a
  end

  test "a symbol block given to post calls that method of the app" do
    screen = start { view { label "" } }
    screen.app.post(&:quit)
    assert_false screen.deliver.running?
  end

  test "a symbol block given to on calls that method of the app" do
    screen = start do
      state n: 0
      def bump = state.n += 1
      on("a", :paste, &:bump)
      on(&:bump)
      view { label state.n }
    end
    screen.press("a")
    screen.paste("x")
    screen.press("z")
    assert_equal 3, screen.state.n
  end

  test "a method block still gets the key, with no change" do
    screen = start do
      state got: []
      def initialize
        super
        @sink = []
      end
      def note(key) = state.got << key
      on("a") { |key| [key].each(&method(:note)) }
      view { label "" }
    end
    assert_equal ["a"], screen.press("a").state.got
  end

  test "a symbol block given to every calls that method of the app" do
    screen = start do
      state n: 0
      def tick = state.n += 1
      every(1, &:tick)
      view { label state.n }
    end
    assert_equal 2, screen.advance(2).state.n
  end

  test "a symbol block given to view calls that method of the app" do
    screen = start do
      def draw = label("drawn")
      view(&:draw)
    end
    assert_equal "drawn", screen.to_s.strip
  end

  test "a focus on a missing name leaves a blur as it was" do
    screen = start do
      state a: ""
      on(:f1) { focus nil }
      on(:f2) { focus :nope }
      view do
        input :a
        label focused?(nil) ? "blurred" : "focused"
      end
    end
    screen.press(:f1, :f2, "x")
    assert_true screen.app.focused?(nil)
    assert_equal ["", "blurred"], [screen.state.a, screen.to_s.split("\n").last.rstrip]
  end

  test "an unmet focus request in a fresh app ends at the first widget" do
    app = Kudamono.app do
      state a: ""
      def initialize
        super
        focus :nope
      end
      view { input :a }
    end
    assert_equal "x", start(app).press("x").state.a
  end

  test "focusing into a dialog as it opens still returns the focus when it closes" do
    [:yes, :nope].each do |name|
      screen = dialog_app
      screen.app.class.on(:f4) do
        state.open = true
        focus name
      end
      screen = start(screen.app.class)
      screen.press(:tab, :f4)
      assert_equal [:yes], focused(screen)
      screen.press(:f2)
      assert_equal [:other], focused(screen), "after focus #{name.inspect}"
    end
  end

  test "a symbol block given to a layout calls that method of the app" do
    [:vertical, :horizontal, :grid, :overlay].each do |layout|
      options = layout == :grid ? { columns: 1 } : {}
      screen = start do
        def sidebar = label("side")
        view { send(layout, title: "x", **options, &:sidebar) }
      end
      assert_include screen.to_s, "side", layout.to_s
    end
  end

  test "lambdas and method objects may take fewer arguments than a block is given" do
    screen = start do
      state q: "", log: []
      def save = state.log << :save
      def one(key, extra = :none) = state.log << [key, extra]
      def rest(*keys) = state.log << keys
      on("a", &-> { state.log << :a })
      on(change: :q, &->(value) { state.log << value })
      on("m") { nil }
      view { input(:q, &method(:save)) }
    end
    screen.press(:enter, "x")
    assert_equal [:save, "x"], screen.state.log

    screen = start do
      state log: []
      on("a", &-> { state.log << :a })
      on("b", &->(key, extra = :none) { state.log << [key, extra] })
      on("c", &->(*keys) { state.log << keys })
      view { label "" }
    end
    screen.press("a", "b", "c")
    assert_equal [:a, ["b", :none], ["c"]], screen.state.log
  end

  test "a symbol block can call a private method, but not one that isn't there" do
    screen = start do
      state n: 0
      on("s", &:save)
      on("t", &:nope)
      view { label state.n }

      private

      def save = state.n += 1
    end
    assert_equal 1, screen.press("s").state.n
    error = assert_raise(NoMethodError) { screen.press("t") }
    assert_equal :nope, error.name
  end

  test "a symbol block passes its method the arguments that it requires" do
    screen = start do
      state draft: "", log: [], n: 0
      def add(value) = state.log << [:add, value]
      def pick(key, extra = :none) = state.log << [key, extra]
      def seen(value, before) = state.log << [before, value]
      def optional(key = :none) = state.log << [:optional, key]
      on("a", &:pick)
      on("b", &:optional)
      on(change: :n, &:seen)
      on(:f1) { state.n += 1 }
      view { input(:draft, &:add) }
    end
    screen.press(:enter)
    screen.app.focus(nil)
    screen.press(:esc, "a", "b", :f1)
    assert_equal [[:add, ""], ["a", :none], [:optional, :none], [0, 1]], screen.state.log
  end

  test "the view does not run again after it quits on its first run" do
    runs = 0
    screen = start do
      view do
        runs += 1
        button("x") { nil }
        quit
      end
    end
    assert_false screen.running?
    assert_equal 1, runs
  end

  test "bindings take ranges and sets of keys, also inside arrays" do
    screen = start do
      state got: []
      on("a".."c") { |key| state.got << key }
      on(Set["d", "e"]) { |key| state.got << key }
      on(["f", ["g".."h", Set[:up]]]) { |key| state.got << key }
      view { label "" }
    end
    keys = %w[a b c d e f g h] + [:up]
    assert_equal keys, screen.press(*keys).state.got
  end


  # The keys, of those pressed, that reached the binding for `bound`.
  def reaching(bound, *keys)
    screen = start do
      state got: []
      on(bound) { |key| state.got << key }
      view { label "" }
    end
    screen.press(*keys).state.got
  end

  test "a number as a key stands for its text" do
    assert_equal ["1"], reaching(1, "1", "2")
    assert_equal %w[1 9], reaching(1..9, "0", "1", "9")
  end

  test "a key may be named by a symbol or a string" do
    assert_equal ["q"], reaching(:q, "q")
    assert_equal [:enter], reaching("enter", :enter)
    assert_equal [:ctrl_a], reaching("ctrl_a", :ctrl_a)
    assert_equal ["é"], reaching(:é, "é")
    assert_equal %w[q], reaching([Set[:q]], "q")
  end

  test "a control character as a string is the key it sends" do
    { "\n" => :enter, "\t" => :tab, "\e" => :esc, "\x7F" => :backspace, "\x01" => :ctrl_a, :"\n" => :enter }.each do |bound, key|
      assert_equal [key], reaching(bound, key), bound.inspect
    end
    assert_equal [" "], reaching(" ", " ")
  end

  test "a subclass replaces a binding however the key is written" do
    parent = Kudamono.app do
      state got: []
      on("q") { state.got << :parent }
      view { label "" }
    end
    child = Class.new(parent) { on(:q) { state.got << :child } }
    assert_equal [:child], start(child).press("q").state.got
  end

  test "an app's own classes are not shadowed by the framework's" do
    Object.const_set(:Timer, Class.new)
    found = nil
    app = Class.new(Kudamono::App) do
      define_method(:noop) {}
      class_eval "def mine = Timer"
      view { label "" }
    end
    found = start(app).app.mine
    assert_same ::Timer, found
    assert_empty Kudamono::App.constants
  ensure
    Object.send(:remove_const, :Timer)
  end

  test "an app may have class methods named like what the framework reads" do
    parent = Kudamono.app do
      def self.timers = %w[work rest]
      def self.bindings = nil
      def self.watchers = nil
      def self.defaults = nil
      def self.catch_all = nil
      state n: 0, log: []
      every(1) { state.n += 1 }
      on("a") { state.n += 10 }
      on(change: :n) { |n| state.log << n }
      on { |key| state.log << key }
      view { label state.n }
    end
    [parent, Class.new(parent)].each do |app|
      screen = start(app).press("a", "z").advance(1)
      assert_equal [10, "z", 11], screen.state.log
      assert_equal %w[work rest], app.timers
    end
  end

  test "every rejects an interval that is no number" do
    [nil, "1"].each do |interval|
      assert_raise_message("every needs a positive interval") { Kudamono.app { every(interval) { nil } } }
    end
  end


  # The focused one of the buttons :a and :b, as `focus`, `focused?` and the screen tell it.
  def assert_focus(name, screen)
    assert_equal name, screen.app.kudamono.focus
    assert screen.app.focused?(name)
    assert_nil screen.app.kudamono.previous_focus
  end

  test "a focus asked for in the second build is settled" do
    screen = start do
      state skip: true, got: []
      view do
        focus(:b) if focused?(:a) && state.skip
        button("A", name: :a) { state.got << :a }
        button("B", name: :b) { state.got << :b }
      end
    end
    assert_focus :b, screen
    assert_equal [:b], screen.press(:enter).state.got
  end

  test "a view that keeps moving the focus stops being rebuilt, and ends consistent" do
    screen = start do
      state runs: 0, got: []
      view do
        state.runs += 1
        focus(focused?(:a) ? :b : :a) if state.runs > 1
        button("A", name: :a) { state.got << :a }
        button("B", name: :b) { state.got << :b }
      end
    end
    assert_operator screen.state.runs, :<=, 5
    focus = screen.app.kudamono.focus
    assert_focus focus, screen
    assert_equal [focus], screen.press(:enter).state.got
  end

  test "a view that asks for a missing name is built no more than twice" do
    screen = start do
      state runs: 0
      view do
        state.runs += 1
        focus :nope
        button("A", name: :a) {}
      end
    end
    assert_equal 2, screen.state.runs
    assert_equal :a, screen.app.kudamono.focus
  end

  # Two inputs under a dialog with a button, which F1 opens and closes.
  def blurring_app
    start do
      state open: false, a: "", b: ""
      on(:f1) { state.open = !state.open }
      on(:f2) { focus nil }
      on(:f3) do
        focus nil
        state.open = true
      end
      view do
        overlay grow: 1 do
          vertical { [input(:a), input(:b)] }
          button("x", name: :x) {} if state.open
        end
      end
    end
  end

  test "a blur is back when the dialog that was entered closes" do
    screen = blurring_app.press(:f2, :f1, :tab)
    assert screen.app.focused?(:x)
    screen.press(:f1)
    assert screen.app.focused?(nil)
    assert_empty screen.app.kudamono.covered
    screen.press(:tab)
    assert screen.app.focused?(:a)
  end

  test "a widget that had the focus gets it back though the dialog was blurred" do
    screen = blurring_app.press(:f1, :f2, :tab, :f1)
    assert screen.app.focused?(:a)
    screen = blurring_app.press(:f3, :tab, :f1)
    assert screen.app.focused?(:a)
  end

  test "a blur stays when the dialog closes without being entered" do
    screen = blurring_app.press(:f2, :f1, :f1)
    assert screen.app.focused?(nil)
    assert_empty screen.app.kudamono.covered
    screen.press(:tab)
    assert screen.app.focused?(:a)
  end

  test "a blur inside a dialog is back when a dialog over it closes" do
    screen = stacked_app
    screen.press(:f5, :f1, :tab, :f5, :f1, :tab)
    assert_equal [:deeper], focused(screen)
    screen.press(:f2)
    assert screen.app.focused?(nil)
    screen.press(:tab, :f2)
    assert screen.app.focused?(nil)
  end
end
