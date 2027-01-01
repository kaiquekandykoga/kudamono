# frozen_string_literal: true

require "app_helper"

class PointerTest < AppTestCase
  test "a click on a button focuses it and runs its block" do
    ui = start do
      state pressed: []
      view do
        button("One", name: :one) { state.pressed << :one }
        button("Two", name: :two) { state.pressed << :two }
      end
    end
    ui.click("Two")
    assert_equal [:two], ui.state.pressed
    assert ui.app.focused?(:two)
  end

  def field(value, width: 10, **options)
    app = Kudamono.app do
      state name: value, other: ""
      view do
        input :other
        input :name, width: width, **options
      end
    end
    start(app, width: 20, height: 5)
  end

  # What typing at the clicked cell gives shows where the cursor went.
  def typed_at(ui, column, row = 1)
    ui.click(column, row)
    ui.type("|")
    ui.state.name
  end

  test "a click on an input focuses it and puts the cursor at the cell" do
    ui = field("hello")
    assert_equal "he|llo", typed_at(ui, 2)
    assert ui.app.focused?(:name)
  end

  test "a click past the end of a text puts the cursor at the end" do
    assert_equal "hello|", typed_at(field("hello"), 8)
  end

  test "a click on either cell of a wide character puts the cursor before it" do
    assert_equal "a|漢b", typed_at(field("a漢b"), 1)
    assert_equal "a|漢b", typed_at(field("a漢b"), 2)
    assert_equal "a漢|b", typed_at(field("a漢b"), 3)
  end

  test "a click on a masked input counts in mask glyphs" do
    assert_equal "漢|字", typed_at(field("漢字", mask: true), 1)
  end

  test "a click on a placeholder puts the cursor at the start" do
    assert_equal "|", typed_at(field("", placeholder: "Name"), 3)
  end

  test "a click on a scrolled input goes by what was drawn" do
    ui = field("abcdefghij", width: 5)
    ui.app.focus(:name)
    ui.deliver
    assert_equal "ghij", ui.to_s.lines[1].strip
    assert_equal "abcdefg|hij", typed_at(ui, 1)
  end

  test "a click on an input without focus goes by its start, which is what is drawn" do
    assert_equal "a|bcdefghij", typed_at(field("abcdefghij", width: 5), 1)
  end

  test "a click in a multiline input goes to the row and column" do
    ui = field("one\nthree\nx", multiline: true)
    assert_equal "one\nth|ree\nx", typed_at(ui, 2, 2)
  end

  test "a click past a row or below the last one goes to its end or the last row" do
    assert_equal "one|\nthree", typed_at(field("one\nthree", multiline: true), 8, 1)
    assert_equal "one\nth|ree", typed_at(field("one\nthree", multiline: true, height: 4), 2, 4)
  end

  test "a click in a scrolled multiline input goes by the rows as drawn" do
    ui = field("a\nbb\ncc\ndd", multiline: true, height: 2)
    ui.app.focus(:name)
    ui.deliver
    assert_equal "a\nbb\nc|c\ndd", typed_at(ui, 1, 1)
  end

  test "up after a click keeps the clicked column" do
    ui = field("abcd\nx\nabcd", multiline: true)
    ui.app.focus(:name)
    ui.press(:up)
    ui.click(3, 3)
    ui.press(:up, :up)
    ui.type("|")
    assert_equal "abc|d\nx\nabcd", ui.state.name
  end

  # Records which child of which layout a click reached.
  def layouts
    start(width: 20, height: 6) do
      state got: []
      view do
        vertical name: :outer, grow: 1, keys: { click: ->(index) { state.got << [:outer, index] } } do
          label "title"
          horizontal border: :single, gap: 2, height: 3,
                     keys: { click: ->(index) { state.got << [:inner, index] } } do
            label "ab"
            label "cd"
          end
          input :name
        end
      end
      state name: ""
    end
  end

  def clicked(ui, *at)
    ui.state.got = []
    ui.click(*at)
    ui.state.got
  end

  test "a layout's :click gets the index of the child clicked, the innermost layout first" do
    ui = layouts
    assert_equal [[:inner, 0]], clicked(ui, "ab")
    assert_equal [[:inner, 1]], clicked(ui, "cd")
    assert_equal [[:outer, 0]], clicked(ui, "title")
  end

  test "a layout's :click gets nil on its border, gap and empty space" do
    ui = layouts
    assert_equal [[:inner, nil]], clicked(ui, 0, 1)
    assert_equal [[:inner, nil]], clicked(ui, 3, 2)
    assert_equal [[:inner, nil]], clicked(ui, 15, 2)
    assert_equal [[:outer, nil]], clicked(ui, 3, 5)
  end

  test "a click focuses the named layout around what was clicked" do
    ui = layouts
    ui.app.focus(:name)
    ui.deliver
    ui.click("ab")
    assert ui.app.focused?(:outer)
  end

  test "an input takes the click from the layouts around it" do
    assert_equal [], clicked(layouts, 0, 4)
  end

  test "a layout without :click passes it on to the one around it, with its own index" do
    ui = start do
      state got: []
      view do
        vertical keys: { click: ->(index) { state.got << index } } do
          label "a"
          vertical keys: { up: -> {} } do
            label "b"
          end
        end
      end
    end
    ui.click("b")
    assert_equal [1], ui.state.got
  end

  test "a click takes the focus to the innermost widget, and leaves it where there is none" do
    ui = start(width: 20, height: 6) do
      view do
        vertical name: :outer do
          vertical name: :inner do
            label "in"
          end
          label "out"
        end
        label "beside"
        button("Go", name: :go) {}
      end
    end
    ui.click("in")
    assert ui.app.focused?(:inner)
    ui.click("out")
    assert ui.app.focused?(:outer)
    ui.click("beside")
    assert ui.app.focused?(:outer)
  end

  test "a button keeps the click from the layouts around it" do
    ui = start do
      state got: []
      view do
        vertical keys: { click: ->(index) { state.got << index } } do
          button("Go") { state.got << :go }
        end
      end
    end
    ui.click("Go")
    assert_equal [:go], ui.state.got
  end

  test "symbol blocks and click bound like other keys" do
    ui = start(Class.new(Kudamono::App) do
      state got: []
      view do
        vertical keys: { "click" => :picked } do
          label "a"
        end
      end

      define_method(:picked) { |index| state.got << index }
    end)
    ui.click("a")
    assert_equal [0], ui.state.got
  end

  test "a click never runs on(:click) or the catch-all" do
    ui = start do
      state got: []
      on(:click) { state.got << :bound }
      on { |key| state.got << key }
      view { label "a" }
    end
    ui.click("a")
    ui.press(:click)
    assert_equal [], ui.state.got
  end

  test "grid cells and children side by side have their own index" do
    ui = start do
      state got: []
      view do
        grid columns: 2, keys: { click: ->(index) { state.got << index } } do
          %w[a b c d].each { |name| label name }
        end
        horizontal keys: { click: ->(index) { state.got << index } } do
          label "x", width: 3
          label "y"
        end
      end
    end
    %w[b c d y].each { |name| ui.click(name) }
    assert_equal [1, 2, 3, 1], ui.state.got
  end

  def list(target: 0)
    start(width: 20, height: 4) do
      state got: [], row: target
      view do
        vertical count: 100, scroll_to: state.row, height: 4,
                 keys: { click: ->(index) { state.got << index } } do |index|
          index == 52 ? button("item 52") { state.got << :button } : label("item #{index}")
        end
      end
    end
  end

  test "a counted list gives the index among all its children" do
    ui = list(target: 50)
    ui.click("item 49")
    ui.click(10, 3)
    assert_equal [49, 50], ui.state.got
  end

  test "a button in a row of a counted list is clicked" do
    ui = list(target: 53)
    ui.click("item 52")
    assert_equal [:button], ui.state.got
  end

  # A dialog over a button, and a notice over both.
  def dialog
    app = Kudamono.app do
      state got: [], open: true, notice: false
      on(:up) { state.got << :bound }
      view do
        overlay grow: 1, keys: { click: ->(index) { state.got << [:layer, index] } } do
          vertical keys: { click: -> { state.got << :below }, up: -> { state.got << :below_up } } do
            button("Under") { state.got << :under }
          end
          if state.open
            vertical border: :single, width: 12, height: 3, keys: { click: -> { state.got << :dialog } } do
              button("OK") { state.got << :ok }
            end
          end
          label "note" if state.notice
        end
      end
    end
    start(app, width: 30, height: 9)
  end

  test "a click on a button inside a dialog presses it" do
    ui = dialog
    ui.click("OK")
    assert_equal [:ok], ui.state.got
  end

  test "a click beside a dialog or on a covered button is ignored" do
    ui = dialog
    ui.click(0, 8)
    ui.click("Under")
    assert_equal [], ui.state.got
  end

  test "a click on the dialog itself reaches it and the layouts around it" do
    ui = dialog
    ui.click(10, 3)
    assert_equal [:dialog], ui.state.got
  end

  test "a layer of labels only takes its own clicks, above the dialog" do
    ui = dialog
    ui.state.notice = true
    ui.deliver
    ui.click("note")
    assert_equal [[:layer, 2]], ui.state.got
  end

  test "once the dialog is gone what it covered is reached" do
    ui = dialog
    ui.state.open = false
    ui.deliver
    ui.click("Under")
    assert_equal [:under], ui.state.got
  end

  test "a click whose block quits, removes its button or opens a dialog" do
    app = Kudamono.app do
      state step: :go, got: []
      view do
        overlay keys: { click: -> { state.got << :layout } } do
          vertical do
            button("Gone", name: :gone) { state.step = :open } if state.step == :go
            button("Quit") { quit }
          end
          button("OK", name: :ok) { state.step = :done } if state.step == :open
        end
      end
    end
    ui = start(app, width: 30, height: 9)
    ui.click("Gone")
    assert ui.app.focused?(:ok)
    assert_not_include ui.to_s, "Gone"
    ui.click("OK")
    ui.click("Quit")
    assert !ui.running?
    assert_equal [], ui.state.got
  end

  test "hidden widgets are not clicked" do
    ui = start(width: 20, height: 3) do
      state got: []
      view do
        horizontal keys: { click: ->(index) { state.got << index } } do
          button("A", width: 0) { state.got << :hidden }
          button("B", height: 0) { state.got << :hidden }
          label "c"
        end
      end
    end
    ui.click(0, 0)
    assert_equal [2], ui.state.got
  end

  test "what is clipped away is not there to be clicked" do
    ui = start(width: 20, height: 6) do
      state got: []
      view do
        vertical border: :single, height: 3, keys: { click: ->(index) { state.got << index } } do
          button("one") { state.got << :one }
          button("two") { state.got << :two }
        end
        label "after"
      end
    end
    ui.click(1, 2)
    ui.click("after")
    assert_equal [nil], ui.state.got
  end

  # Two lists with keys, neither with the focus, and bindings around them.
  def panes
    start(width: 20, height: 8) do
      state got: [], name: "", text: "a\nb\nc"
      on(:up) { |key| state.got << [:bound, key] }
      on { |key| state.got << [:rest, key] }
      view do
        input :name
        vertical keys: { down: ->(key) { state.got << [:outer, key] } } do
          vertical keys: { up: ->(key) { state.got << [:list, key] } } do
            label "item"
          end
          label "between"
        end
        input :text, multiline: true
        label "bare"
        button("Go") {}
      end
    end
  end

  def scrolled(ui, at, direction)
    ui.state.got = []
    ui.scroll(at, direction)
    ui.state.got
  end

  test "the wheel is :up or :down for the layouts under it, whether or not they have focus" do
    ui = panes
    assert_equal [[:list, :up]], scrolled(ui, "item", :up)
    assert_equal [[:outer, :down]], scrolled(ui, "item", :down)
  end

  test "the wheel that no layout takes goes to the app's binding, and no further" do
    ui = panes
    assert_equal [[:bound, :up]], scrolled(ui, "between", :up)
    assert_equal [], scrolled(ui, "bare", :down)
  end

  test "the wheel has no defaults, and never moves the focus" do
    ui = panes
    ui.scroll("Go", :down)
    assert ui.app.focused?(:name)
  end

  test "the wheel moves the cursor of a focused multiline input under it" do
    ui = panes
    ui.click("c")
    assert_equal [], scrolled(ui, "a", :up)
    ui.type("|")
    assert_equal "a\n|b\nc", ui.state.text
  end

  test "the wheel leaves an input without focus as it is" do
    ui = panes
    assert_equal [[:bound, :up]], scrolled(ui, "a", :up)
    ui.app.focus(:text)
    ui.deliver
    ui.type("|")
    assert_equal "a\nb\nc|", ui.state.text
  end

  test "the wheel is ignored on what a dialog covers" do
    ui = start(width: 30, height: 9) do
      state got: []
      on(:up) { state.got << :bound }
      view do
        overlay grow: 1 do
          vertical keys: { up: -> { state.got << :below } } do
            label "under"
          end
          vertical(border: :single, width: 12, height: 3) { button("OK") {} }
        end
      end
    end
    ui.scroll("under", :up)
    assert_equal [], ui.state.got
    ui.scroll("OK", :up)
    assert_equal [:bound], ui.state.got
  end

  def hoverable
    Kudamono.app do
      state b: "", dialog: false
      view do
        vertical name: :side, border: :single, height: 4 do
          button("Go", name: :go) { state.dialog = true }
          input :b
        end
        vertical name: :files, count: 40, scroll_to: 20, height: 3 do |index|
          label "file #{index}", bg: (:bright_black if hovered?(:files, index))
        end
        label "on go" if hovered?(:go)
        label "on nothing" if hovered?(nil)
      end
    end
  end

  def hovered(ui) = %i[side go b files].select { |name| ui.app.hovered?(name) }

  test "hovered? tells what named things the pointer is over, inside them too" do
    ui = start(hoverable, height: 12)
    assert_equal [], hovered(ui)
    assert_include ui.to_s, "on nothing"
    ui.hover("Go")
    assert_equal %i[side go], hovered(ui)
    assert_include ui.to_s, "on go"
    assert_true ui.app.hovered?("go")
    assert_true ui.app.hovered?(:side, 0)
    assert_false ui.app.hovered?(:side, 1)
    assert_false ui.app.hovered?(nil)
    ui.hover(1, 2)
    assert_equal %i[side b], hovered(ui)
    ui.hover(0, 11)
    assert_equal [], hovered(ui)
    assert_true ui.app.hovered?(nil)
  end

  test "hovered? with an index counts among all of a counted list" do
    ui = start(hoverable, height: 12)
    ui.hover("file 19")
    index = (0...40).select { |row| ui.app.hovered?(:files, row) }
    assert_equal [19], index
    assert_equal :bright_black, ui.style_at("file 19").bg
    assert_nil ui.style_at("file 20").bg
  end

  test "a click and a drag also say where the pointer is" do
    ui = start(hoverable, height: 12)
    ui.drag("Go", "file 19")
    assert_equal %i[files], hovered(ui)
    ui.click("Go")
    assert_equal %i[side go], hovered(ui)
  end

  test "what an overlay covers is not hovered" do
    app = Kudamono.app do
      view do
        overlay grow: 1 do
          vertical(name: :under) { button("Under") { nil } }
          vertical(name: :dialog, width: 6, height: 1) { button("OK", name: :ok) { nil } }
        end
      end
    end
    ui = start(app)
    ui.hover("Under")
    assert_false ui.app.hovered?(:under)
    ui.hover("OK")
    assert_true ui.app.hovered?(:dialog)
    assert_true ui.app.hovered?(:ok)
    assert_false ui.app.hovered?(:under)
  end

  test "screen.hover needs a cell on the screen" do
    ui = start(hoverable, height: 12)
    assert_raise(ArgumentError) { ui.hover(0, 12) }
    assert_raise(ArgumentError) { ui.hover("nowhere") }
  end

  # Rows of a scrolling list, the one under the pointer marked.
  def marked_rows(**list)
    Kudamono.app do
      state above: true, dialog: false
      view do
        overlay grow: 1 do
          vertical do
            button("Above", name: :above) { nil } if state.above
            vertical(name: :l, scroll: true, grow: 1, **list) do
              20.times { |i| label "row #{i}#{"*" if hovered?(:l, i)}" }
            end
          end
          vertical(name: :dialog, width: 10, height: 3, border: :single) { label "hi" } if state.dialog
        end
      end
    end
  end

  def starred(ui) = ui.to_s.scan(/row (\d+)\*/).flatten.map(&:to_i)

  test "what is under a still pointer is found again when a list scrolls" do
    ui = start(marked_rows, height: 6)
    ui.hover("row 1")
    ui.scroll("row 1", :down)
    assert_equal [4], starred(ui)
    assert_true ui.app.hovered?(:l, 4)
    assert_false ui.app.hovered?(:l, 1)
  end

  test "what is under a still pointer is found again when what is above it goes" do
    ui = start(marked_rows, height: 6)
    ui.hover("row 1")
    ui.state.above = false
    ui.deliver
    assert_equal [2], starred(ui)
    assert_false ui.app.hovered?(:above)
  end

  test "a dialog that opens over a still pointer takes what is hovered, and gives it back" do
    ui = start(marked_rows, height: 6)
    ui.hover(8, 3)
    before = starred(ui)
    ui.state.dialog = true
    ui.deliver
    assert_true ui.app.hovered?(:dialog)
    assert_equal [], starred(ui)
    ui.state.dialog = false
    ui.deliver
    assert_equal before, starred(ui)
    assert_false ui.app.hovered?(:dialog)
  end

  test "what is under a still pointer is found again when the size changes" do
    ui = start(marked_rows, height: 6)
    ui.hover("row 2")
    ui.resize(20, 3)
    assert_false ui.app.hovered?(:l, 2)
    assert_true ui.app.hovered?(nil)
    ui.resize(20, 6)
    assert_equal [2], starred(ui)
  end

  test "wheel turns and moves that come before a draw all count" do
    ui = start(marked_rows, height: 6)
    ui.hover("row 1")
    2.times { ui.scroll("row 1*", :down) if starred(ui) == [1] }
    ui.scroll(0, 2, :down)
    assert_equal [7], starred(ui)
  end

  # The runtime of an app with the mouse asked for as `mouse`, and how often it drew.
  def mouse_runtime(mouse)
    draws = []
    app = Kudamono.app do
      state n: 0
      on("x") { state.n += 1 }
      view do
        label "seen" if hovered?(:go)
        button("Go", name: :go) { nil }
        draw(height: 1) { draws << true }
      end
    end
    runtime = Kudamono::Runtime.new(app.new, clock: -> { 0.0 }, mouse: mouse)
    runtime.resize(20, 5)
    [runtime, draws]
  end

  def click_and_press(runtime)
    runtime.press(Kudamono::Keys::Mouse.new(:click, 0, 3))
    runtime.press("x")
    runtime.canvas.to_s
  end

  test "with mouse: true a click says nothing of where the pointer is later" do
    runtime, draws = mouse_runtime(true)
    click_and_press(runtime)
    draws.clear
    runtime.press("x")
    assert_equal [], draws
  end

  test "nothing is drawn aside before the pointer has been seen" do
    runtime, draws = mouse_runtime(:hover)
    runtime.press("x")
    assert_equal [], draws
  end

  # An input that a list of three rows shows only the first two rows of.
  def peeking
    start(width: 16, height: 9) do
      state text: "WXEL H92BMZ\n7s"
      view do
        vertical(name: :l, scroll: true, height: 3) do
          label "q"
          input :text, multiline: true, width: 5, height: 3
        end
        button("z", name: :z) {}
      end
    end
  end

  test "a drag in an input partly out of sight selects what it goes over" do
    ui = peeking
    ui.drag([3, 1], [1, 1])
    ui.press(:ctrl_c)
    assert_equal "XE", ui.copied
  end

  test "a click in an input partly out of sight leaves it where it was clicked" do
    ui = peeking
    before = ui.to_s.split("\n").first(3).map(&:strip)
    ui.click(1, 1)
    assert ui.app.focused?(:text)
    assert_equal before, ui.to_s.split("\n").first(3).map(&:strip)
  end

  test "a focus that the view moves on for the click is shown as usual" do
    ui = start(width: 16, height: 3) do
      state text: ""
      view do
        vertical(name: :l, scroll: true, height: 3) do
          input :text
          label "a\nb\nc"
          button("far", name: :far) {}
        end
        focus :far if focused?(:text)
      end
    end
    ui.app.focus(:l)
    ui.deliver.click(0, 0)
    assert_include ui.to_s, "far"
  end

  test "the wheel over a focused input recalls nothing, and goes on to the bindings" do
    ui = start(width: 20, height: 5) do
      state got: [], line: "draft", text: "draft", sent: ["old"]
      on(:up, :down) { |key| state.got << key }
      view do
        input :line, history: state.sent
        input :text, multiline: true, history: state.sent
      end
    end
    %i[line text].each do |name|
      ui.app.focus(name)
      ui.deliver
      y = name == :line ? 0 : 1
      ui.state.got = []
      ui.scroll(0, y, :up)
      ui.scroll(0, y, :down)
      assert_equal %i[up down], ui.state.got, name.to_s
      assert_equal "draft", ui.state[name], name.to_s
    end
  end
end
