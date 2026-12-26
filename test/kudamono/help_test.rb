# frozen_string_literal: true

require "app_helper"

class HelpTest < AppTestCase
  test "on describes a binding, with the keys as a block gets them, in the order written" do
    ui = start do
      on("q", :esc, help: "quit") { quit }
      on(:space, :f1..:f2, help: :more) { nil }
      on("x") { nil }
      on(:ctrl_h, help: nil) { nil }
      view { label "" }
    end
    assert_equal [[["q", :esc], "quit"], [[" ", :f1, :f2], "more"]], ui.app.help
    assert_true ui.app.help.all? { |entry| entry.frozen? && entry.all?(&:frozen?) }
    assert_true ui.app.help.frozen?
  end

  test "identical entries stay apart" do
    ui = start do
      on("a", help: "go") { nil }
      on("b", help: "go") { nil }
      view { label "" }
    end
    assert_equal [[["a"], "go"], [["b"], "go"]], ui.app.help
  end

  test "help needs keys and a block, and no change:" do
    [-> { on(help: "x") { nil } }, -> { on("a", help: "x") },
     -> { on("a", change: :n, help: "x") { nil } }, -> { on(change: :n, help: "x") { nil } }].each do |words|
      assert_raise(ArgumentError) { Kudamono.app(&words) }
    end
  end

  test "a later on takes the key from the earlier entry, described or not" do
    ui = start do
      on("a", "b", help: "first") { nil }
      on("c", help: "gone") { nil }
      on("a", help: "second") { nil }
      on("c") { nil }
      view { label "" }
    end
    assert_equal [[["b"], "first"], [["a"], "second"]], ui.app.help
  end

  test "a subclass inherits, adds after, and rebinding or dropping a key removes it" do
    base = Kudamono.app do
      on("a", "b", help: "base") { nil }
      on("c", help: "dropped") { nil }
      view { label "" }
    end
    child = Class.new(base) do
      on("d", help: "child") { nil }
      on("a") { nil }
      on("c")
    end
    assert_equal [[["b"], "base"], [["d"], "child"]], start(child).app.help
    assert_equal 2, start(base).app.help.size
  end

  def panes(&extra)
    app = Kudamono.app do
      on("q", help: "quit") { quit }
      on(:enter, help: "submit") { nil }
      view do
        vertical name: :outer, keys: { x: -> {}, "y" => -> {} }, help: { %w[x y] => "outer" } do
          vertical name: :files, keys: { x: -> {}, up: -> {} }, help: { %i[up down] => "move", x: "cut" } do
            button("Open") { nil }
          end
        end
      end
    end
    app.class_eval(&extra) if extra
    app
  end

  test "the layouts around the focus come first, innermost first, without what is taken further in" do
    ui = start(panes)
    ui.app.focus(:files)
    ui.deliver
    assert_equal [[%i[up down], "move"], [["x"], "cut"], [["y"], "outer"], [["q"], "quit"], [[:enter], "submit"]],
                 ui.app.help
  end

  test "layouts that are not around the focus say nothing" do
    ui = start(panes)
    ui.app.focus(:outer)
    ui.deliver
    assert_equal [[%w[x y], "outer"], [["q"], "quit"], [[:enter], "submit"]], ui.app.help
    ui.app.focus(nil)
    ui.deliver
    assert_equal [[["q"], "quit"], [[:enter], "submit"]], ui.app.help
  end

  test "a focused widget takes its keys from the bindings and from layouts that handle them" do
    ui = start(panes)
    ui.press(:tab, :tab)
    # The button takes Enter, which the app's binding then never gets.
    assert_equal [[%i[up down], "move"], [["x"], "cut"], [["y"], "outer"], [["q"], "quit"]], ui.app.help
  end

  test "a layout may describe a key that the widget inside uses" do
    ui = start do
      view { vertical(help: { enter: "open", " " => nil }) { button("Go") { nil } } }
    end
    assert_equal [[[:enter], "open"]], ui.app.help
  end

  test "an input takes printable keys and what edits it, enter only with a block" do
    app = lambda do |block|
      Kudamono.app do
        state name: ""
        on("q", :left, help: "app") { nil }
        on(:enter, :esc, help: "more") { nil }
        view { input :name, &block }
      end
    end
    assert_equal [[%i[enter esc], "more"]], start(app.call(nil)).app.help
    assert_equal [[[:esc], "more"]], start(app.call(proc {})).app.help
  end

  test "help needs a hash" do
    assert_raise_message(/help needs a hash/) { start { view { vertical(help: [:a]) { nil } } } }
  end

  test "a later key in the same hash replaces the earlier" do
    ui = start do
      view do
        vertical(name: :v, help: { %i[up down] => "move", up: "top" }) { label "" }
      end
    end
    assert_equal [[[:down], "move"], [[:up], "top"]], ui.app.help
  end

  test "help in the view is about the view being built" do
    ui = start(width: 40) do
      on("q", help: "quit") { quit }
      view do
        vertical(name: :list, help: { up: "move" }) { label "list" }
        label help.map { |keys, text| "#{keys.join("/")} #{text}" }.join(", ")
      end
    end
    assert_equal "list\nup move, q quit", ui.to_s.rstrip
    ui.press(:tab)
    assert_equal "list\nup move, q quit", ui.to_s.rstrip
    ui.app.focus(nil)
    assert_equal "list\nq quit", ui.deliver.to_s.rstrip
  end

  test "a view whose help never settles is built a few times at most" do
    builds = 0
    ui = start do
      view do
        builds += 1
        vertical(name: :v, help: { a: builds }) { label help.size.to_s }
      end
    end
    assert_equal Kudamono::Runtime::MAX_BUILDS, builds
    assert_true ui.running?
  end

  test "an app's own help is left alone" do
    ui = start(Kudamono.app do
      state help: "state"
      on("q", help: "quit") { quit }
      view { label "#{help} #{state.help}" }
      define_method(:help) { "mine" }
    end)
    assert_equal "mine state", ui.to_s.rstrip
    ui.press("q")
    assert_false ui.running?
  end
end

class InputHelpTest < AppTestCase
  test "help goes by the focus asked for by an input's name:" do
    ui = start do
      state a: "", b: ""
      on(:f1) { focus(:second) }
      view do
        input :a
        vertical(keys: { f2: -> {} }, help: { f2: "clear" }) { input :b, name: :second }
      end
    end
    assert_equal [], ui.app.help
    assert_equal [[[:f2], "clear"]], ui.press(:f1).app.help
  end

  test "help shows a binding on an input's key only while the input wouldn't take it" do
    ui = start do
      state text: ""
      on(:ctrl_y, help: "yank") { nil }
      on(:ctrl_c, help: "stop") { nil }
      view { input :text }
    end
    both = [[[:ctrl_y], "yank"], [[:ctrl_c], "stop"]]
    assert_equal both, ui.app.help
    assert_equal both, ui.press("a", "b").app.help
    assert_equal [[[:ctrl_c], "stop"]], ui.press(:ctrl_underscore).app.help
    assert_equal both, ui.press(:ctrl_y).app.help
    assert_equal [[[:ctrl_y], "yank"]], ui.press(:shift_left).app.help
  end

  test "help shows a binding on up or down while a multiline input has no row to go to" do
    ui = start do
      state text: "a\nb"
      on(:up, help: "previous") { nil }
      on(:down, help: "next") { nil }
      view { input :text, multiline: true }
    end
    assert_equal [[[:down], "next"]], ui.app.help
    assert_equal [[[:up], "previous"]], ui.press(:up).app.help
  end

  test "help goes by the wrapped rows of a multiline input from the first screen on" do
    ui = start(width: 5) do
      state text: "aaaa bbbb"
      on(:up, help: "previous") { nil }
      on(:down, help: "next") { nil }
      view { input :text, multiline: true }
    end
    assert_equal [[[:down], "next"]], ui.app.help
  end

  test "help: false describes nothing, as nil does" do
    ui = start do
      on("a", help: "shared") { nil }
      on("a", help: false) { nil }
      on("q", help: false) { nil }
      on(change: :n, help: false) { nil }
      state n: 0
      view do
        vertical(name: :v, help: { "x" => false, "y" => "why" }, keys: { "x" => -> {} }) { button("Go") { nil } }
      end
    end
    assert_equal [[["y"], "why"]], ui.app.help
  end

  test "help: false on a layout is no help" do
    ui = start { view { vertical(help: false) { label "x" } } }
    assert_equal [], ui.app.help
  end
end

# `takes?` must say of each key what `handle` does with it.
class TakesTest < Test::Unit::TestCase
  SPECIAL = %i[up down left right home end page_up page_down insert delete] + (1..12).map { |n| :"f#{n}" }
  MODIFIED = (SPECIAL + %i[enter tab backspace]).product(["", "alt_", "ctrl_", "shift_", "alt_shift_"])
                                                  .map { |key, modifier| :"#{modifier}#{key}" }
  LETTERS = ("a".."z").flat_map { |letter| [:"ctrl_#{letter}", :"alt_#{letter}", :"alt_ctrl_#{letter}"] }
  OTHERS = %i[esc shift_tab ctrl_space ctrl_backslash ctrl_right_bracket ctrl_caret ctrl_underscore alt_space]
  KEYS = (["a", "+", " ", "é"] + MODIFIED + LETTERS + OTHERS + [:paste]).freeze

  def assert_agrees(&make)
    KEYS.each do |key|
      widget = make.call
      pressed = key == :paste ? Kudamono::Keys::Paste.new("x") : key
      # Asked first, as handling the key may use up what it was taken for.
      takes = widget.takes?(key)
      assert_equal widget.handle(pressed), takes, key.inspect
    end
  end

  def input(kind, value, **options)
    state = Kudamono::State.new(text: value)
    kind.new(:text, state: state, memory: {}, **options)
  end

  test "an input" do
    [nil, proc {}].each { |on_enter| assert_agrees { input(Kudamono::Widgets::Input, "ab cd", on_enter: on_enter) } }
  end

  test "a multiline input, with the cursor between other rows" do
    [nil, proc {}].each do |on_enter|
      assert_agrees do
        input(Kudamono::Widgets::MultilineInput, "ab\ncd\nef", on_enter: on_enter).tap { |i| i.handle(:up) }
      end
    end
  end

  test "a multiline input, with the cursor on the first and last rows" do
    ["ab\ncd\nef", "ab"].each do |value|
      [[], %i[up up], %i[up up shift_right]].each do |keys|
        assert_agrees do
          input(Kudamono::Widgets::MultilineInput, value).tap { |i| keys.each { |key| i.handle(key) } }
        end
      end
    end
  end

  # An input of each kind, after keys that leave it a selection, steps or neither.
  test "an input with a selection, steps to undo or redo, a mask or no text" do
    selected = %i[shift_left]
    undone = ["x", "y", :left, "z", :ctrl_underscore]
    [Kudamono::Widgets::Input, Kudamono::Widgets::MultilineInput].each do |kind|
      [["ab cd", {}, []], ["ab cd", {}, selected], ["ab cd", { mask: true }, selected], ["ab cd", {}, ["x"]],
       ["ab cd", {}, undone], ["", {}, []]].each do |value, options, keys|
        # Up and down need a row to go to, so the cursor goes between two.
        if kind == Kudamono::Widgets::MultilineInput && !value.empty?
          value = "ab\n#{value}\nef"
          keys = [:up, *keys]
        end
        assert_agrees do
          input(kind, value, copy: ->(_) {}, **options).tap { |i| keys.each { |key| i.handle(key) } }
        end
      end
    end
  end

  test "asking whether an input takes a key writes nothing" do
    memory = {}
    widget = Kudamono::Widgets::Input.new(:text, state: Kudamono::State.new(text: "ab"), memory: memory)
    before = memory.dup
    KEYS.each { |key| widget.takes?(key) }
    assert_equal before, memory
  end

  test "a button" do
    assert_agrees { Kudamono::Widgets::Button.new("Go", key: :go, on_press: -> {}) }
  end

  test "a layout takes what its keys: handle" do
    layout = Kudamono::Widgets::Vertical.new
    layout.keys = { "a" => ->(_) {}, paste: ->(_) {}, up: nil }
    ["a", :paste, :up, "b"].each do |key|
      pressed = key == :paste ? Kudamono::Keys::Paste.new("x") : key
      assert_equal layout.handle(pressed), layout.takes?(key), key.inspect
    end
  end
end
