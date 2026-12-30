# frozen_string_literal: true

require "app_helper"

class ScrollTest < AppTestCase
  # A screen of `height` rows with a scroller of numbered rows.
  def numbers(count = 20, height: 5, **options)
    app = Kudamono.app do
      state count: count, pressed: []
      on(:up, :down) { |key| state.pressed << key }
      view do
        vertical(name: :list, scroll: true, grow: 1, **options) do
          state.count.times { |i| label "row #{i}" }
        end
      end
    end
    start(app, height: height)
  end

  def rows(screen) = screen.to_s.scan(/row (\d+)/).flatten.map(&:to_i)

  def first(screen) = rows(screen).first

  test "arrows, pages, home and end move it, and a key that cannot move goes on" do
    screen = numbers
    assert_equal [0, 1, 2, 3, 4], rows(screen)
    screen.press(:down, :down)
    assert_equal 2, first(screen)
    screen.press(:page_down)
    assert_equal 6, first(screen)
    screen.press(:page_up, :up)
    assert_equal 1, first(screen)
    screen.press(:end)
    assert_equal [15, 16, 17, 18, 19], rows(screen)
    assert_equal [], screen.state.pressed
    screen.press(:down)
    screen.press(:home, :up)
    assert_equal 0, first(screen)
    assert_equal %i[down up], screen.state.pressed
  end

  test "it scrolls by row through one label taller than the area, within border and padding" do
    screen = start(height: 6) do
      view do
        vertical(name: :help, scroll: true, border: :single, padding: 1) { label "a\nb\nc\nd\ne" }
      end
    end
    inside = -> { screen.to_s.scan(/[a-e]/) }
    assert_equal %w[a b], inside.()
    screen.press(:down)
    assert_equal %w[b c], inside.()
    screen.press(:page_down)
    assert_equal %w[c d], inside.()
    screen.press(:end)
    assert_equal %w[d e], inside.()
  end

  test "gaps scroll as rows and hidden children take none" do
    screen = start(height: 3) do
      view do
        vertical(name: :list, scroll: true, gap: 1) do
          label "a"
          label "h", height: 0
          label "b"
          label "c"
        end
      end
    end
    seen = -> { screen.to_s.split("\n", -1) }
    assert_equal ["a", "", "b"], seen.()
    screen.press(:down)
    assert_equal ["", "b", ""], seen.()
    screen.press(:end)
    assert_equal ["b", "", "c"], seen.()
  end

  test "a list that fits takes no key" do
    screen = numbers(3)
    screen.press(:down)
    assert_equal %i[down], screen.state.pressed
  end

  test "its own keys and what is inside come before it" do
    screen = start(height: 3) do
      state note: "a\nb", got: nil
      view do
        vertical(name: :list, scroll: true, keys: { page_down: ->(key) { state.got = key } }) do
          input :note, multiline: true
          label "1\n2\n3\n4"
        end
      end
    end
    screen.press(:tab, :up)
    assert screen.app.focused?(:note)
    screen.press(:page_down)
    assert_equal :page_down, screen.state.got
    assert_equal "a", screen.to_s.lines.first.strip
    # The cursor is on the first row, so up is not the input's; nor the list's, at its top.
    screen.press(:down)
    assert_equal "a", screen.to_s.lines.first.strip
    screen.press(:down)
    assert_equal "b", screen.to_s.lines.first.strip
  end

  test "content added further down leaves it where it is, and removed pulls it back" do
    screen = numbers
    screen.press(:page_down)
    screen.state.count = 40
    assert_equal 4, first(screen.deliver)
    screen.state.count = 7
    assert_equal [2, 3, 4, 5, 6], rows(screen.deliver)
    screen.state.count = 2
    assert_equal [0, 1], rows(screen.deliver)
  end

  test "a resize keeps the offset within the content" do
    screen = numbers
    screen.press(:end)
    screen.resize(20, 10)
    assert_equal (10..19).to_a, rows(screen)
    screen.resize(20, 5)
    assert_equal 10, first(screen)
  end

  test "scroll: :end follows the end until scrolled up, and again once back at it" do
    screen = numbers(scroll: :end)
    assert_equal 15, first(screen)
    screen.state.count = 25
    assert_equal 20, first(screen.deliver)
    screen.press(:up)
    screen.state.count = 30
    assert_equal 19, first(screen.deliver)
    screen.press(:end)
    screen.state.count = 31
    assert_equal 26, first(screen.deliver)
    screen.press(:up, :down)
    screen.state.count = 32
    assert_equal 27, first(screen.deliver)
  end

  test "scroll: :end starts following once a short list grows" do
    screen = numbers(2, scroll: :end)
    screen.state.count = 20
    assert_equal 15, first(screen.deliver)
  end

  test "scroll: true never follows the end" do
    screen = numbers
    screen.press(:end)
    screen.state.count = 30
    assert_equal 15, first(screen.deliver)
  end

  test "scroll: false and nil are a plain vertical" do
    [false, nil].each do |scroll|
      screen = start(height: 3) { view { vertical(scroll: scroll) { 9.times { |i| label "row #{i}" } } } }
      assert_equal 0, first(screen.press(:down))
    end
  end

  test "name: false is no name, which scroll needs" do
    error = assert_raise(ArgumentError) { start { view { vertical(scroll: true, name: false) } } }
    assert_match(/scroll needs a name/, error.message)
  end

  test "wrong arguments are refused" do
    [[{ scroll: :top, name: :a }, /invalid scroll :top/],
     [{ scroll: 1, name: :a }, /invalid scroll 1/],
     [{ scroll: true }, /scroll needs a name/],
     [{ scroll: :end, name: :a, scroll_to: 0 }, /scroll_to/]].each do |options, message|
      error = assert_raise(ArgumentError) { start { view { vertical(**options) } } }
      assert_match message, error.message
    end
  end

  test "it goes when the view has no list of its name, and a new one starts over" do
    screen = start(height: 3) do
      state shown: true
      view do
        vertical(name: :list, scroll: true) { 9.times { |i| label "row #{i}" } } if state.shown
      end
    end
    screen.press(:end)
    screen.state.shown = false
    screen.deliver
    screen.state.shown = true
    assert_equal 0, first(screen.deliver)
  end

  def fed(height: 5)
    app = Kudamono.app do
      state text: "", lines: 30, by: nil, got: :none
      on(:page_up, :page_down) { |key| scroll :messages, key }
      on(:ctrl_x) { state.got = scroll(state.by[0], state.by[1]) }
      view do
        vertical(name: :messages, scroll: :end, grow: 1) { state.lines.times { |i| label "row #{i}" } }
        input :text
      end
    end
    screen = start(app, height: height)
    screen.app.focus(:text)
    screen.deliver
  end

  test "the app can scroll it by name while the focus is elsewhere" do
    screen = fed
    assert_equal 26, first(screen)
    screen.press(:page_up)
    assert_equal 23, first(screen)
    screen.press(:page_down, :page_up, :page_up)
    assert_equal 20, first(screen)
    { up: 19, down: 20, home: 0, end: 26, -10 => 16, 3 => 19 }.each do |by, row|
      screen.app.scroll(:messages, by)
      assert_equal row, first(screen.deliver), by.to_s
    end
    screen.app.scroll("messages", 100)
    assert_equal 26, first(screen.deliver)
  end

  test "the app's scroll returns nil, ignores other names and refuses other amounts" do
    screen = fed
    [%i[nothing up], [:text, :up], [nil, 3]].each do |by|
      screen.state.by = by
      assert_nil screen.press(:ctrl_x).state.got
    end
    assert_equal 26, first(screen)
    [:left, 1.5, "up", nil].each do |by|
      assert_raise(ArgumentError) { screen.app.scroll(:messages, by) }
    end
    # A name that isn't there may yet be a horizontal's, which :left is a move of.
    [:sideways, 1.5, "up", nil].each do |by|
      assert_raise(ArgumentError) { screen.app.scroll(:nothing, by) }
    end
  end

  # A scroller of `count` rows, each a button or a label, which says how many were built.
  def counted(count = 100_000, height: 5, **options)
    app = Kudamono.app do
      state built: 0, clicked: nil, count: count
      view do
        state_built = 0
        vertical(name: :list, count: state.count, scroll: true, grow: 1,
                 keys: { click: ->(row) { state.clicked = row } }, **options) do |i|
          state_built += 1
          label "row #{i}"
        end
        state.built = state_built unless state.built == state_built
      end
    end
    start(app, height: height)
  end

  test "a counted list scrolls building only what can be in sight" do
    screen = counted
    assert_operator screen.state.built, :<, 20
    screen.press(:end)
    assert_equal (99_995..99_999).to_a, rows(screen)
    screen.press(:up)
    assert_equal 99_994, first(screen)
    screen.press(:page_up)
    assert_equal 99_990, first(screen)
    screen.press(:home)
    assert_equal (0..4).to_a, rows(screen)
    screen.press(:down, :page_down)
    assert_equal 5, first(screen)
    assert_operator screen.state.built, :<, 30
    screen.click("row 7")
    assert_equal 7, screen.state.clicked
  end

  test "a counted list is moved by any number of rows" do
    screen = counted
    screen.app.scroll(:list, 50_000)
    assert_equal 50_000, first(screen.deliver)
    screen.app.scroll(:list, -7)
    assert_equal 49_993, first(screen.deliver)
    screen.app.scroll(:list, 10**9)
    assert_equal 99_995, first(screen.deliver)
    assert_operator screen.state.built, :<, 30
  end

  test "a counted list of higher rows fills its area at the end" do
    screen = start(height: 6) do
      view do
        vertical(name: :list, count: 50, scroll: :end, gap: 1) { |i| label "row #{i}\nmore" }
      end
    end
    assert_equal [48, 49], rows(screen)
    screen.press(:page_up)
    assert_equal [46, 47], rows(screen)
    screen.press(:end)
    assert_equal [48, 49], rows(screen)
  end

  test "a counted list that loses children stays within them" do
    screen = counted
    screen.press(:end)
    screen.state.count = 10
    assert_equal (5..9).to_a, rows(screen.deliver)
    screen.state.count = 0
    assert_equal [], rows(screen.deliver)
    screen.press(:down, :end)
    screen.state.count = 3
    assert_equal [0, 1, 2], rows(screen.deliver)
  end

  # Presses keys as they come from one read: the view is rebuilt after each, drawn after all.
  def burst(app_class, *keys, height: 5)
    runtime = Kudamono::Runtime.new(app_class.new, clock: -> { 0.0 })
    runtime.resize(20, height)
    before = runtime.canvas.to_s
    keys.each { |key| runtime.press(key) }
    after = runtime.canvas.to_s
    assert_equal after, runtime.canvas.to_s, "drawing again changes nothing"
    [before, after].map { |text| text.scan(/row (\d+)/).flatten.map(&:to_i).first }
  end

  test "several keys before a draw all count" do
    [nil, 1000].each do |count|
      app = Kudamono.app do
        view do
          if count
            vertical(name: :list, count: count, scroll: true) { |i| label "row #{i}" }
          else
            vertical(name: :list, scroll: true) { 100.times { |i| label "row #{i}" } }
          end
        end
      end
      assert_equal [0, 13], burst(app, *[:down] * 13)
      assert_equal [0, 7], burst(app, *[:page_down] * 3, *[:up] * 5)
      assert_equal [0, 1], burst(app, :end, :home, :up, :down)
    end
  end

  test "the wheel moves three rows, focused or not, and goes on where it can't" do
    screen = start(height: 6) do
      state name: "", pressed: []
      on(:up, :down) { |key| state.pressed << key }
      view do
        input :name
        vertical(name: :list, scroll: true, height: 4) { 10.times { |i| label "row #{i}" } }
      end
    end
    screen.scroll("row 0", :down)
    assert_equal 3, first(screen)
    assert screen.app.focused?(:name)
    screen.scroll("row 3", :down)
    screen.scroll("row 6", :down)
    assert_equal [6, 7, 8, 9], rows(screen)
    assert_equal %i[down], screen.state.pressed
    screen.scroll("row 6", :up)
    assert_equal 3, first(screen)
  end

  test "its own keys take the wheel before it, and a multiline input inside keeps it" do
    screen = start(height: 4) do
      state note: "a\nb\nc", got: nil
      view do
        vertical(name: :list, scroll: true, keys: { down: ->(key) { state.got = key } }) do
          9.times { |i| label "row #{i}" }
        end
      end
    end
    screen.scroll("row 0", :down)
    assert_equal [0, :down], [first(screen), screen.state.got]
  end

  test "a click on a row focuses the list" do
    screen = start do
      state name: ""
      view do
        input :name
        vertical(name: :list, scroll: true) { label "row 0" }
      end
    end
    screen.click("row 0")
    assert screen.app.focused?(:list)
  end

  test "of nested ones the inner moves first and the outer when the inner is at its edge" do
    screen = start(height: 4) do
      view do
        vertical(name: :outer, scroll: true) do
          vertical(name: :inner, scroll: true, height: 3) { 5.times { |i| label "in #{i}" } }
          4.times { |i| label "out #{i}" }
        end
      end
    end
    seen = -> { screen.to_s.split("\n", -1) }
    screen.app.focus(:inner)
    screen.deliver
    screen.press(:down, :down)
    assert_equal ["in 2", "in 3", "in 4", "out 0"], seen.()
    screen.press(:down)
    assert_equal ["in 3", "in 4", "out 0", "out 1"], seen.()
    screen.press(:up)
    assert_equal ["in 2", "in 3", "out 0", "out 1"], seen.()
    screen.scroll("in 2", :up)
    # The outer still has its first row out of sight.
    assert_equal ["in 1", "in 2"], seen.().take(2)
    screen.scroll("in 1", :down)
    screen.scroll("in 3", :down)
    assert_equal ["out 0", "out 1", "out 2", "out 3"], seen.()
  end

  test "it works as a layer of an overlay" do
    screen = start(height: 5) do
      view do
        overlay do
          label "under\n" * 5
          vertical(name: :help, scroll: true, border: :single, width: 9, height: 4) { 9.times { |i| label "row #{i}" } }
        end
      end
    end
    assert_equal [0, 1], rows(screen)
    screen.press(:down)
    assert_equal [1, 2], rows(screen)
    screen.scroll("row 1", :down)
    assert_equal [4, 5], rows(screen)
  end

  # A screen of three rows with a scroller around ten buttons, `nested` in a layout or not.
  def form(nested: false, **options)
    app = Kudamono.app do
      view do
        vertical(name: :form, scroll: true, grow: 1, **options) do
          buttons = -> { 10.times { |i| button("b#{i}", name: :"b#{i}") { nil } } }
          nested ? vertical(border: :single, &buttons) : buttons.()
        end
      end
    end
    start(app, height: 3)
  end

  def buttons(screen) = screen.to_s.scan(/b(\d)/).flatten.map(&:to_i)

  test "moving the focus to a widget out of sight scrolls to show it" do
    screen = form
    assert screen.app.focused?(:form)
    screen.press(*[:tab] * 3)
    assert_equal [0, 1, 2], buttons(screen)
    screen.press(:tab, :tab)
    assert_equal [2, 3, 4], buttons(screen)
    screen.press(:shift_tab, :shift_tab)
    assert_equal [2, 3, 4], buttons(screen)
    screen.press(:shift_tab)
    assert_equal [1, 2, 3], buttons(screen)
  end

  test "it may be scrolled away from the focus, and focusing the list itself moves nothing" do
    screen = form
    screen.press(:tab, :end)
    assert_equal [7, 8, 9], buttons(screen)
    screen.deliver
    assert_equal [7, 8, 9], buttons(screen)
    screen.press(:shift_tab)
    assert screen.app.focused?(:form)
    assert_equal [7, 8, 9], buttons(screen)
    screen.press(:tab)
    assert_equal [0, 1, 2], buttons(screen)
  end

  test "the rows of a widget deep inside count, not those of the child it is in" do
    screen = form(nested: true)
    screen.app.focus(:b6)
    assert_equal [4, 5, 6], buttons(screen.deliver)
    screen.app.focus(:b1)
    assert_equal [1, 2, 3], buttons(screen.deliver)
  end

  test "a focused widget taller than the area is shown from its start" do
    screen = start(height: 3) do
      state note: "1\n2\n3\n4\n5"
      view do
        vertical(name: :form, scroll: true) do
          label "a\nb\nc"
          input :note, multiline: true
        end
      end
    end
    screen.press(:tab)
    assert_equal %w[1 2 3], screen.to_s.split
  end

  # Six lines of text, with the cursor after the last, in a list of three rows.
  def tall_input
    start(height: 3) do
      state note: "1\n2\n3\n4\n5\n6"
      view { vertical(name: :form, scroll: true, grow: 1) { input :note, multiline: true } }
    end
  end

  test "a click in an input higher than the list leaves what was clicked in place" do
    screen = tall_input
    screen.press(:page_down)
    assert_equal %w[3 4 5], screen.to_s.split
    screen.click(0, 1)
    assert screen.app.focused?(:note)
    assert_equal %w[3 4 5], screen.to_s.split
  end

  test "a click in a tall input below a label leaves what was clicked in place" do
    screen = start(height: 3) do
      state note: "1\n2\n3\n4\n5\n6"
      view do
        vertical(name: :form, scroll: true, grow: 1) do
          label "h"
          input :note, multiline: true
        end
      end
    end
    screen.press(:page_down)
    assert_equal %w[2 3 4], screen.to_s.split
    screen.click(0, 1)
    assert screen.app.focused?(:note)
    assert_equal %w[2 3 4], screen.to_s.split
  end

  test "it follows the focus into a scroller inside" do
    screen = start(height: 4) do
      view do
        vertical(name: :outer, scroll: true) do
          label "top\n" * 3
          vertical(name: :inner, scroll: true, height: 3) do
            6.times { |i| button("b#{i}", name: :"b#{i}") { nil } }
          end
        end
      end
    end
    screen.app.focus(:b5)
    screen.deliver
    assert_equal [3, 4, 5], buttons(screen)
    screen.app.focus(:b0)
    screen.deliver
    assert_equal [0, 1, 2], buttons(screen)
  end

  test "Tab goes down a counted list of buttons" do
    screen = start(height: 3) do
      view do
        vertical(name: :form, count: 1000, scroll: true) { |i| button("row #{i}", name: :"b#{i}") { nil } }
      end
    end
    screen.press(*[:tab] * 8)
    assert screen.app.focused?(:b7)
    assert_equal [5, 6, 7], rows(screen)
  end

  test "growing children fill what is left, and an endless height means the visible area" do
    screen = start(height: 4) do
      view do
        vertical(name: :list, scroll: true, grow: 1) do
          label "a"
          label "g", grow: 1
          label "z"
        end
      end
    end
    assert_equal "a\ng\n\nz", screen.to_s
    endless = start(height: 3) do
      view do
        vertical(name: :list, scroll: true) do
          label "a"
          label "b", height: Float::INFINITY
          label "c"
        end
      end
    end
    assert_equal "b", endless.press(:down).to_s.strip
    assert_equal "c", endless.press(:end).to_s.split.last
  end

  test "a second list of a name is drawn, and stays at its start" do
    screen = start(height: 4) do
      view do
        2.times { vertical(name: :same, scroll: true, height: 2) { 5.times { |i| label "row #{i}" } } }
      end
    end
    screen.press(:down)
    assert_equal [1, 2, 0, 1], rows(screen)
  end

  test "help leaves out the app's keys that the list takes, those that can move it" do
    screen = start(height: 3) do
      on(:up, help: "older") { nil }
      on(:down, help: "newer") { nil }
      on(:page_down, help: "more") { nil }
      view do
        vertical(name: :list, scroll: true, grow: 1, keys: { page_down: ->(_) { nil } }) do
          9.times { |i| label "row #{i}" }
        end
      end
    end
    offered = -> { screen.deliver.app.help.map(&:last) }
    assert_equal ["older"], offered.()
    screen.press(:down)
    assert_equal [], offered.()
    screen.press(:end)
    assert_equal ["newer"], offered.()
  end

  # A list of `n` rows that takes :up and :down only while it can scroll, over what `help` says.
  def described(n = 20, **options)
    app = Kudamono.app do
      state n: n
      on(:down, help: "next") {}
      on(:up, help: "prev") {}
      view do
        vertical(name: :list, scroll: true, height: 4, **options) { state.n.times { |i| label "r#{i}" } }
        label help.map { |_, text| text }.join(",")
      end
    end
    start(app, width: 12, height: 6)
  end

  def told(screen) = screen.to_s.split("\n").last

  test "help is right on the first paint, without the keys the list takes once drawn" do
    screen = described
    assert_equal "prev", told(screen)
    assert_equal ["prev"], screen.app.help.map(&:last)
  end

  test "help is right at once when the content of the list changes" do
    screen = described
    screen.state.n = 2
    screen.deliver
    assert_equal "next,prev", told(screen)
    screen.state.n = 20
    screen.deliver
    assert_equal "prev", told(screen)
  end

  test "help is right at once after a resize, and for help asked outside the view" do
    app = Kudamono.app do
      on(:down, help: "next") {}
      view { vertical(name: :list, scroll: true, grow: 1) { 8.times { |i| label "r#{i}" } } }
    end
    screen = start(app, width: 12, height: 10)
    assert_equal ["next"], screen.app.help.map(&:last)
    screen.resize(12, 4)
    assert_equal [], screen.app.help
    screen.resize(12, 10)
    assert_equal ["next"], screen.app.help.map(&:last)
  end

  test "a layout's description of a list's keys is right on the first paint too" do
    screen = start(height: 4) do
      view do
        vertical(help: { down: "outer" }) do
          vertical(name: :list, scroll: true, height: 3) { 9.times { |i| label "r#{i}" } }
        end
        label help.size.to_s
      end
    end
    assert_equal "0", told(screen)
  end

  # How often a draw block runs for a start and a key.
  def draws(&words)
    runs = []
    app = Kudamono.app do
      on("x") {}
      class_exec(&words) if words
      view do
        vertical(name: :list, scroll: true, height: 3) { 9.times { |i| label "r#{i}" } }
        draw(height: 1) { runs << true }
      end
    end
    start(app).press("x")
    runs.size
  end

  test "nothing is drawn twice for an app without descriptions" do
    assert_equal 2, draws
  end

  test "a view that never settles stops being built" do
    builds = 0
    screen = start(height: 4) do
      on(:down, help: "next") {}
      view do
        builds += 1
        rows = help.empty? ? 1 : 9
        vertical(name: :list, scroll: true, height: 3) { rows.times { |i| label "r#{i}" } }
      end
    end
    assert_operator builds, :<=, 30
    assert screen.running?
  end

  test "a view that quits while building is not drawn or built again" do
    seen = []
    start(height: 4) do
      on(:down, help: "next") {}
      view do
        seen << :build
        quit
        help
        vertical(name: :list, scroll: true, height: 3) { draw(height: 9) { seen << :draw } }
      end
    end
    assert_equal %i[build draw], seen
  end

  # A list that "o" opens, moved by `moves` just as it does.
  def opened(*moves, **options)
    app = Kudamono.app do
      state open: false
      on("o") do
        state.open = true
        moves.each { |name, by| scroll(name, by) }
      end
      view do
        next label("closed") unless state.open

        if options[:count]
          vertical(name: :list, scroll: true, grow: 1, **options) { |i| label "row #{i}" }
        else
          vertical(name: :list, scroll: true, grow: 1) { 20.times { |i| label "row #{i}" } }
        end
      end
    end
    start(app, height: 5)
  end

  # A counted list of numbered rows that scrolls when "j" runs the block.
  def held(count, screen: 12, **options, &moves)
    app = Kudamono.app do
      on("j") { instance_exec(&moves) }
      view { vertical(name: :list, count: count, scroll: true, **options) { |i| label "row #{i}" } }
    end
    start(app, height: screen)
  end

  test "page keys that come together go by the page of a counted list, not of the screen" do
    screen = held(1000, height: 4, border: :single) { 30.times { scroll :list, :page_down } }
    assert_equal 30, first(screen.press("j"))
  end

  test "a very long way in a counted list counts the gaps of the children that are not built" do
    screen = held(1000, height: 5, gap: 1) { scroll :list, 100 }
    assert_equal 50, first(screen.press("j"))
  end

  test "keys that come together reach the start of a counted list with gaps" do
    screen = held(19, height: 9, gap: 1, scroll: :end) { 24.times { scroll :list, :page_up } }
    assert_equal 0, first(screen.press("j"))
  end

  test "a list that a block has yet to show is scrolled once it is there" do
    assert_equal [15, 16, 17, 18, 19], rows(opened(%i[list end]).press("o"))
  end

  test "moves for a list that isn't there yet add up, in order" do
    assert_equal 13, first(opened([:list, :end], [:list, :up], [:list, -1]).press("o"))
    assert_equal 2, first(opened([:list, :down], ["list", 1]).press("o"))
  end

  test "a counted list builds the rows it is to be scrolled to" do
    assert_equal [495, 496, 497, 498, 499], rows(opened(%i[list end], count: 500).press("o"))
  end

  test "a scroll before the run counts for the first build" do
    app = Kudamono.app do
      view { vertical(name: :list, scroll: true, grow: 1) { 20.times { |i| label "row #{i}" } } }
    end
    early = Class.new(app) do
      def initialize
        super
        scroll(:list, :end)
      end
    end
    assert_equal 15, first(start(early, height: 5))
  end

  test "a move that no list takes is dropped with the build" do
    screen = opened
    screen.app.scroll(:list, :end)
    screen.app.scroll(:nothing, :end)
    screen.deliver
    assert_equal 0, first(screen.press("o"))
  end

  test "what say draws takes none of the view's waiting moves" do
    app = Kudamono.app do
      state open: false
      on("o") do
        scroll(:list, :end)
        say { vertical(name: :list, scroll: true) { label "said" } }
        state.open = true
      end
      view { vertical(name: :list, scroll: true, height: 2) { 9.times { |i| label "row #{i}" } } if state.open }
    end
    screen = Kudamono::Testing.start(app, width: 20, height: 5, inline: true)
    assert_equal [7, 8], rows(screen.press("o"))
  end
end

class ScrollCursorTest < AppTestCase
  # An input under a heading, in a list of the height of the screen.
  def form(text = "", height: 3, **options)
    app = Kudamono.app do
      state text: text
      view do
        vertical(name: :list, scroll: true, grow: 1) do
          label "h"
          input :text, multiline: true, **options
        end
      end
    end
    start(app, width: 10, height: height).press(:tab)
  end

  def seen(screen) = screen.to_s.split("\n", -1).map(&:strip)

  test "the row of the cursor is kept in sight while typing" do
    screen = form.press("a", :enter, "b", :enter, "c", :enter, "d", :enter, "e")
    assert_equal %w[c d e], seen(screen)
    assert_equal ["c", "d", ""], seen(screen.press(:backspace))
    assert_equal ["c", "d", ""], seen(screen.press(:up, :up))
    assert_equal %w[b c d], seen(screen.press(:up))
    assert_equal %w[a b c], seen(screen.press(:up))
    assert_equal %w[b c d], seen(screen.press(:down, :down, :down))
    assert_equal ["d", "", ""], seen(screen.press(:down, :enter))
  end

  test "text that wraps is followed too" do
    screen = form.type("aaaaaaaaabbbbbbbbbcccccccccd")
    assert_equal %w[aaaaaaaaab bbbbbbbbcc cccccccd], seen(screen)
  end

  test "scrolling away stays until something is typed or moved in the input" do
    %i[type move].each do |how|
      screen = form("1\n2\n3\n4\n5\n6")
      screen.app.scroll(:list, :home)
      assert_equal %w[h 1 2], seen(screen.deliver)
      assert_equal %w[h 1 2], seen(screen.deliver)
      how == :type ? screen.type("x") : screen.press(:left)
      assert_equal ["4", "5", how == :type ? "6x" : "6"], seen(screen)
    end
  end

  test "an input of one line that was scrolled away comes back into sight when typed in" do
    app = Kudamono.app do
      state text: ""
      view do
        vertical(name: :list, scroll: true, border: :single, padding: 1) do
          label "a\nb"
          input :text
          label "c\nd\ne\nf"
        end
      end
    end
    screen = start(app, width: 10, height: 7).press(:tab)
    screen.app.scroll(:list, :end)
    assert_not_include screen.deliver.to_s, "x"
    assert_include screen.type("x").to_s, "x"
    assert_equal "x", seen(screen)[2].delete("│").strip
  end

  test "an input with a height of its own is followed by the row it shows the cursor on" do
    app = Kudamono.app do
      state text: "1\n2\n3\n4\n5\n6"
      view do
        vertical(name: :list, scroll: true, grow: 1) do
          label "a\nb\nc"
          input :text, multiline: true, height: 3
        end
      end
    end
    screen = start(app, width: 10, height: 2).press(:tab).type("x")
    assert_equal %w[5 6x], seen(screen)
  end

  test "it follows into a scroller inside, and the one around that" do
    app = Kudamono.app do
      state text: ""
      view do
        vertical(name: :outer, scroll: true, grow: 1) do
          label "top\n" * 3
          vertical(name: :inner, scroll: true, height: 3) do
            label "in"
            input :text, multiline: true
          end
        end
      end
    end
    screen = start(app, width: 10, height: 2).press(:tab, :tab, "a", :enter, "b", :enter, "c", :enter, "d")
    assert_equal %w[c d], seen(screen)
    screen.app.scroll(:outer, :home)
    screen.deliver.type("e")
    assert_equal %w[c de], seen(screen)
    assert_equal %w[a b], seen(screen.press(:up, :up, :up)).first(2)
  end

  test "it follows in a counted list" do
    app = Kudamono.app do
      state texts: Array.new(20) { "" }
      view do
        vertical(count: 20, name: :list, scroll: true, grow: 1) do |i|
          input i, in: state.texts, multiline: true
        end
      end
    end
    screen = start(app, width: 10, height: 3).press(:tab, "a", :enter, "b", :enter, "c", :enter, "d")
    assert_equal %w[b c d], seen(screen)
  end
end

class ScrollAsideTest < AppTestCase
  test "drawing a child aside to find the focus runs none of its draw blocks" do
    runs = 0
    screen = start(height: 3) do
      state text: ""
      view do
        vertical(name: :list, scroll: true, grow: 1) do
          vertical do
            input :text
            draw(height: 1) { runs += 1 }
          end
        end
      end
    end
    screen.press(:tab)
    runs = 0
    screen.type("x")
    assert_equal 1, runs
  end
end

# The focused widget changing its place in a list, not the focus changing.
class ScrollDisplacedTest < AppTestCase
  # A list of three rows with a button per item, in rows of two widgets if `nested`.
  def items(names = (0..9).to_a, nested: false, **options)
    app = Kudamono.app do
      state items: names
      view do
        vertical(name: :list, scroll: true, height: 3, **options) do
          state.items.each do |i|
            next button("b#{i}", name: :"b#{i}") { nil } unless nested

            horizontal do
              button("x", name: :"x#{i}") { nil }
              button("b#{i}", name: :"b#{i}") { nil }
            end
          end
        end
      end
    end
    start(app, height: 3)
  end

  def seen(screen) = screen.to_s.scan(/b(\d+)/).flatten.map(&:to_i)

  def change(screen, items)
    screen.state.items = items
    seen(screen.deliver)
  end

  def focus(screen, name)
    screen.app.focus(name)
    screen.deliver
  end

  test "rows inserted above the focused one leave it in sight" do
    screen = focus(items, :b1)
    assert_include change(screen, [20, 21, 22, 23, 24, *0..9]), 1
  end

  test "sorting the items keeps the focused one in sight, going down and up" do
    screen = focus(items, :b1)
    assert_include change(screen, (0..9).to_a.reverse), 1
    assert_include change(screen, (0..9).to_a), 1
  end

  test "a focused widget in a row is followed too" do
    screen = focus(items(nested: true), :b1)
    assert_include change(screen, (0..9).to_a.reverse), 1
  end

  test "one that the user scrolled out of sight stays out of it" do
    screen = focus(items, :b1)
    screen.press(:end)
    assert_equal [7, 8, 9], seen(screen)
    assert_equal [6, 7, 8], change(screen, [20, *0..9])
  end

  test "an unchanged place moves nothing" do
    screen = focus(items, :b1)
    screen.press(:down)
    before = seen(screen)
    assert_equal before, change(screen, [*0..9, 10])
  end

  test "a list that follows its end goes on doing so" do
    screen = items(scroll: :end)
    focus(screen, :b8)
    assert_equal [8, 9, 10], change(screen, [20, *0..10])
  end

  test "rows inserted above in a counted list leave the focused one in sight" do
    app = Kudamono.app do
      state items: (0..9).to_a
      view do
        vertical(name: :list, count: state.items.size, scroll: true, height: 3) do |row|
          button("b#{state.items[row]}", name: :"b#{state.items[row]}") { nil }
        end
      end
    end
    screen = focus(start(app, height: 3), :b1)
    assert_include change(screen, [20, 21, 22, 23, *0..9]), 1
  end

  test "moves asked for along with the change are what counts" do
    screen = focus(items, :b1)
    screen.app.scroll(:list, :end)
    assert_equal [7, 8, 9], change(screen, [20, *0..9])
  end
end

# A counted list whose focused row leaves what is built of it.
class ScrollFocusedRowTest < AppTestCase
  def listed(name: :l, **options)
    app = Kudamono.app do
      state shown: true, at: 0
      view do
        vertical do
          button("top", name: :top) { nil }
          next unless state.shown

          list = options.key?(:scroll) ? options : { scroll_to: state.at }
          vertical(name: name, height: 5, count: 50, **list) { |i| button("b#{i}") { nil } }
        end
      end
    end
    start(app, height: 8)
  end

  def seen(screen) = screen.to_s.scan(/b(\d+)/).flatten.map(&:to_i)

  def on_a_row(**options) = listed(**options).press(:tab, :tab)

  test "the list takes the focus, and keys scroll it back" do
    screen = on_a_row(scroll: true).press(:end)
    assert screen.app.focused?(:l)
    screen.press(:home)
    assert_equal [0, 1, 2, 3, 4], seen(screen)
  end

  test "a list with scroll_to takes the focus of a row it no longer builds" do
    screen = on_a_row
    screen.state.at = 40
    assert screen.deliver.app.focused?(:l)
  end

  test "a list that leaves the view gives the focus to the first one" do
    screen = on_a_row(scroll: true)
    screen.state.shown = false
    assert screen.deliver.app.focused?(:top)
  end

  test "a list without a name can't take the focus" do
    screen = on_a_row(name: nil)
    screen.state.at = 40
    assert screen.deliver.app.focused?(:top)
  end
end

# Tab and Shift+Tab into a counted list, which builds only some of its rows.
class ScrollTabTest < AppTestCase
  # A list of 50 buttons, or what `rows` says, between two others unless `alone`.
  def listed(count: 50, alone: false, rows: nil, **options)
    rows ||= ->(i) { button("b#{i}", name: :"b#{i}") { nil } }
    app = Kudamono.app do
      state at: 0
      view do
        vertical do
          button("before", name: :before) { nil } unless alone
          list = options.empty? ? { scroll: true } : options
          vertical(name: :l, count: count, height: 5, **list) { |i| instance_exec(i, &rows) }
          button("after", name: :after) { nil } unless alone
        end
      end
    end
    start(app, height: 8)
  end

  def focus(screen, name)
    screen.app.focus(name)
    screen.deliver
  end

  def seen(screen) = screen.to_s.scan(/b(\d+)/).flatten.map(&:to_i)

  def assert_on(screen, name) = assert(screen.app.focused?(name), "the focus isn't on #{name}")

  test "Shift+Tab from after it goes to its last row" do
    screen = focus(listed, :after).press(:shift_tab)
    assert_on screen, :b49
    assert_equal [45, 46, 47, 48, 49], seen(screen)
  end

  test "Tab from the list scrolled to its end goes to its first row" do
    screen = focus(listed, :l).press(:end, :tab)
    assert_on screen, :b0
    assert_equal [0, 1, 2, 3, 4], seen(screen)
  end

  test "a list that follows its end is entered from its start too" do
    screen = focus(listed(scroll: :end), :before).press(:tab, :tab)
    assert_on screen, :b0
  end

  test "Tab wraps around into the list and out of it" do
    screen = focus(listed(alone: true), :l).press(:shift_tab)
    assert_on screen, :b49
    screen.press(:tab)
    assert_on screen, :l
    screen.press(:tab)
    assert_on screen, :b0
  end

  test "Tab goes from row to row within it" do
    screen = focus(listed, :l).press(*[:tab] * 12)
    assert_on screen, :b11
    assert_on screen.press(:shift_tab), :b10
  end

  test "a list with all its rows built is as before" do
    screen = focus(listed(count: 3), :after).press(:shift_tab)
    assert_on screen, :b2
    assert_on focus(screen, :l).press(:tab), :b0
  end

  test "a list without rows is only itself" do
    screen = focus(listed(count: 0), :after).press(:shift_tab)
    assert_on screen, :l
    assert_on screen.press(:tab), :after
  end

  test "a list without focusable rows at the end takes the focus itself" do
    rows = ->(i) { i == 8 ? button("b8", name: :b8) { nil } : label("row #{i}") }
    screen = focus(listed(rows: rows), :after).press(:shift_tab)
    assert_on screen, :l
    assert_include screen.to_s, "row 49"
  end

  test "a list in a counted list is entered at its end too" do
    app = Kudamono.app do
      view do
        vertical do
          vertical(name: :outer, count: 30, scroll: true, height: 5) do |i|
            vertical(name: :"in#{i}", count: 30, scroll: true, height: 2) do |j|
              button("#{i}.#{j}", name: :"b#{i}_#{j}") { nil }
            end
          end
          button("after", name: :after) { nil }
        end
      end
    end
    assert_on focus(start(app, height: 8), :after).press(:shift_tab), :b29_29
  end

  test "a list under a dialog is left alone" do
    app = Kudamono.app do
      view do
        overlay do
          vertical(name: :l, count: 50, scroll: true) { |i| button("b#{i}", name: :"b#{i}") { nil } }
          horizontal(width: 10, height: 1) do
            button("no", name: :no) { nil }
            button("ok", name: :ok) { nil }
          end
        end
      end
    end
    screen = start(app, height: 5)
    assert_on screen, :no
    assert_on screen.press(:shift_tab), :ok
  end

  test "a list that only follows scroll_to is left where it is" do
    screen = focus(listed(scroll_to: 0), :after).press(:shift_tab)
    assert_on screen, :b7
  end
end

# Tab into a counted list right after a scroll, when the rows built are still those
# of where it was.
class ScrollThenTabTest < AppTestCase
  # A list of buttons between two others, with `count:` if `counted`.
  def listed(counted, count: 50, height: 4, builds: nil)
    app = Kudamono.app do
      view do
        builds&.push(true)
        vertical do
          button("before", name: :before) { nil }
          if counted
            vertical(name: :l, scroll: true, height: height, count: count) { |i| button("b#{i}", name: :"b#{i}") { nil } }
          else
            vertical(name: :l, scroll: true, height: height) { count.times { |i| button("b#{i}", name: :"b#{i}") { nil } } }
          end
          button("after", name: :after) { nil }
        end
      end
    end
    start(app, width: 12, height: height + 2)
  end

  def scrolled(screen, from, *moves)
    screen.app.focus(from)
    screen.deliver
    moves.each do |by|
      screen.app.scroll(:l, by)
      screen.deliver
    end
    screen
  end

  def focused(screen, count)
    [:before, :l, :after, *Array.new(count) { |i| :"b#{i}" }].find { |name| screen.app.focused?(name) }
  end

  test "Tab from the list goes to its first row after it was scrolled down" do
    screen = scrolled(listed(true, count: 18), :l, 8).press(:tab)
    assert_equal :b0, focused(screen, 18)
    assert_include screen.to_s, "b0"
  end

  test "Shift+Tab from after it goes to its last row after it was scrolled up" do
    screen = scrolled(listed(true), :after, :end, -20).press(:shift_tab)
    assert_equal :b49, focused(screen, 50)
    assert_include screen.to_s, "b49"
  end

  test "Tab and Shift+Tab after a scroll go as without count" do
    moves = [[1], [5], [8], [:page_down], [:end], [:end, -3], [:end, -20], [:end, :page_up]]
    [3, 4, 6].product([8, 18, 50], moves, %i[before l after], %i[tab shift_tab]) do |height, count, by, from, key|
      seen = [false, true].map do |counted|
        screen = scrolled(listed(counted, count: count, height: height), from, *by).press(key)
        [focused(screen, count), screen.to_s]
      end
      assert_equal seen.first, seen.last, "height #{height}, #{count} rows, scrolled #{by}, #{key} from #{from}"
    end
  end

  test "entering a list that builds all its rows costs no more builds than without count" do
    costs = [false, true].map do |counted|
      builds = []
      screen = scrolled(listed(counted, count: 6, builds: builds), :l)
      builds.clear
      screen.press(:tab)
      builds.size
    end
    assert_equal costs.first, costs.last
  end
end

# Tab from a row of a counted list that the list was scrolled away from.
class ScrollTabFromFarTest < AppTestCase
  # A button for each row that `every` picks out of `count`, labels for the rest,
  # above a button; with `count:` if `counted`.
  def listed(counted, count:, every:, height: 3)
    app = Kudamono.app do
      view do
        row = ->(i) { (i % every).zero? ? button("b#{i}", name: :"b#{i}") { nil } : label("r#{i}") }
        if counted
          vertical(name: :l, scroll: true, grow: 1, count: count) { |i| row.(i) }
        else
          vertical(name: :l, scroll: true, grow: 1) { count.times { |i| row.(i) } }
        end
        button("out", name: :out) { nil }
      end
    end
    start(app, width: 12, height: height)
  end

  def focused(screen) = screen.app.kudamono.focus

  def both(**options) = [false, true].map { |counted| yield listed(counted, **options) }

  def scrolled(screen, by)
    screen.app.scroll(:l, by)
    screen.deliver
  end

  test "Shift+Tab goes back to the row before the focused one that was scrolled away" do
    both(count: 15, every: 2) do |screen|
      scrolled(screen.press(:tab, :tab), 5).press(:shift_tab)
      assert_equal :b0, focused(screen)
      assert_include screen.to_s, "b0"
    end
  end

  test "Tab goes on to the row after the focused one in a list that was scrolled up" do
    both(count: 9, every: 2) do |screen|
      scrolled(screen.press(:tab, :tab, :tab, :tab), -8).press(:tab)
      assert_equal :b8, focused(screen)
      assert_include screen.to_s, "b8"
    end
  end
end

# Tab through a counted list of 40 rows with a button here and there.
class ScrollTabThroughTest < AppTestCase
  def listed(counted)
    app = Kudamono.app do
      view do
        row = ->(i) { (i % 3).zero? ? button("b#{i}", name: :"b#{i}") { nil } : label("r#{i}") }
        if counted
          vertical(name: :l, scroll: true, grow: 1, count: 40) { |i| row.(i) }
        else
          vertical(name: :l, scroll: true, grow: 1) { 40.times { |i| row.(i) } }
        end
        button("out", name: :out) { nil }
      end
    end
    start(app, width: 12, height: 5)
  end

  def order(screen, key) = Array.new(20) { screen.press(key).app.kudamono.focus }

  test "Tab and Shift+Tab visit the same widgets as without count" do
    %i[tab shift_tab].each do |key|
      assert_equal order(listed(false), key), order(listed(true), key), key.to_s
    end
  end

  test "Tabs that come before a draw go as far as with one" do
    screens = [false, true].map { |counted| listed(counted) }
    screens.each do |screen|
      runtime = screen.instance_variable_get(:@runtime)
      12.times { runtime.press(:tab) }
      screen.deliver
    end
    assert_equal :b33, screens.last.app.kudamono.focus
    assert_include screens.last.to_s, "b33"
    assert_equal screens.first.app.kudamono.focus, screens.last.app.kudamono.focus
  end
end

# Keys for an input in a counted list that was scrolled out of sight.
class ScrollTypingFarTest < AppTestCase
  # Thirty inputs on a screen of three rows, the first one focused and then left behind.
  def records(counted)
    app = Kudamono.app do
      state recs: Array.new(30) { { t: "v" } }
      view do
        if counted
          vertical(name: :l, scroll: true, count: 30, grow: 1) { |i| input :t, in: state.recs[i] }
        else
          vertical(name: :l, scroll: true, grow: 1) { state.recs.each { |rec| input :t, in: rec } }
        end
      end
    end
    screen = start(app, width: 10, height: 3).press(:tab)
    screen.app.scroll(:l, 10)
    screen.deliver
  end

  test "typing and pasting go on into the row, which comes back into sight" do
    [false, true].each do |counted|
      screen = records(counted)
      focus = screen.app.kudamono.focus
      screen.type("Z").type("Y").paste("X")
      assert_equal "vZYX", screen.state.recs[0][:t], "counted: #{counted}"
      assert_equal focus, screen.app.kudamono.focus, "counted: #{counted}"
      assert_include screen.to_s, "vZYX", "counted: #{counted}"
    end
  end
end

# Keys read together, which all come before the one paint.
class ScrollKeysBeforeDrawTest < AppTestCase
  def form(text, **options)
    app = Kudamono.app do
      state text: text
      view do
        vertical(name: :list, scroll: true, height: 3, **options) do
          label "h"
          input :text, multiline: true
        end
      end
    end
    start(app, width: 10, height: 3)
  end

  # The screen after keys that no draw comes between.
  def together(screen, *keys)
    runtime = screen.instance_variable_get(:@runtime)
    keys.each { |key| runtime.press(key) }
    screen.deliver.to_s.split("\n", -1).map(&:strip)
  end

  def nine = (1..9).to_a.join("\n")

  test "Tab and typing leave the cursor of a tall input in sight" do
    assert_equal %w[7 8 9b], together(form(nine), :tab, "b")
  end

  test "a bare Tab still shows a tall input from its start" do
    assert_equal %w[1 2 3], together(form(nine), :tab)
  end

  test "Tab and typing show an input that fits whole" do
    assert_equal %w[1 2 3b], together(form("1\n2\n3"), :tab, "b")
  end
end

# The focused widget pushed out of sight, though it keeps its place among the children.
class ScrollPushedOutTest < AppTestCase
  def form(width: 10, height: 8, nested: false, &above)
    app = Kudamono.app do
      state x: "", top: "1"
      view do
        vertical(name: :l, scroll: true, grow: 1) do
          if nested
            vertical do
              label state.top
              input :x
              label "z\n" * 8
            end
          else
            above ? instance_exec(&above) : label(state.top)
            input :x
            9.times { |i| label "r#{i}" }
          end
        end
      end
    end
    start(app, width: width, height: height)
  end

  def tall = "1\n2\n3\n4\n5"

  test "an input stays in sight when the terminal shrinks" do
    screen = form { 6.times { |i| label "a#{i}" } }.press(:tab).type("a")
    screen.resize(10, 4)
    assert_match(/^a$/, screen.to_s)
  end

  test "an input stays in sight when what is above it grows" do
    [false, true].each do |nested|
      screen = form(height: 4, nested: nested).press(:tab).type("q")
      screen.state.top = tall
      assert_include screen.deliver.to_s, "q", "nested: #{nested}"
    end
  end

  test "an input stays in sight when what is above it wraps" do
    screen = form(width: 20, height: 4) { label "word " * 3, wrap: true }.press(:tab).type("q")
    screen.resize(5, 2)
    assert_include screen.to_s, "q"
  end

  test "one that the user scrolled out of sight stays out of it" do
    screen = form(height: 4).press(:tab).type("q")
    screen.app.scroll(:l, :end)
    screen.deliver
    screen.state.top = tall
    2.times { assert_not_include screen.deliver.to_s, "q" }
  end

  test "the cursor of a tall input stays in sight" do
    screen = start(width: 10, height: 6) do
      state x: "1\n2\n3\n4\n5\n6\n7\n8"
      view do
        vertical(name: :l, scroll: true, grow: 1) do
          label "h"
          input :x, multiline: true
        end
      end
    end
    screen.press(:tab).type("9")
    screen.resize(10, 3)
    assert_include screen.to_s, "89"
  end
end

# A dialog over a list, which leaves the list as it was once closed.
class ScrollCoveredTest < AppTestCase
  # Thirty buttons in a list under a dialog, which F1 opens and closes. F2 asks for
  # another button, F3 scrolls the list and F4 adds rows above.
  def listed(counted)
    app = Kudamono.app do
      state open: false, above: 0
      on(:f1) { state.open = !state.open }
      on(:f2) { focus :b1 }
      on(:f3) { scroll :l, :end }
      on(:f4) { state.above += 5 }
      view do
        overlay grow: 1 do
          if counted
            vertical(name: :l, scroll: true, count: state.above + 30) do |row|
              name = row - state.above
              button("b#{name}", name: :"b#{name}") { nil }
            end
          else
            vertical(name: :l, scroll: true) do
              (-state.above...30).each { |name| button("b#{name}", name: :"b#{name}") { nil } }
            end
          end
          button("ok", name: :ok) { nil } if state.open
        end
      end
    end
    start(app, width: 12, height: 4)
  end

  def both = [false, true].each { |counted| yield listed(counted), "counted: #{counted}" }

  test "a list scrolled away from the focused row stays there" do
    [%i[down down], %i[page_down page_down]].each do |moves|
      both do |screen, message|
        # Rebuilt once more, as a counted list may by then have left the row unbuilt.
        before = screen.press(:tab, *moves).deliver.to_s
        focus = screen.app.kudamono.focus
        screen.press(:f1, :f1)
        assert_equal before, screen.to_s, message
        assert_equal focus, screen.app.kudamono.focus, message
      end
    end
  end

  test "a row that was in sight comes back into it when the dialog's action pushes it out" do
    both do |screen, message|
      screen.press(:tab, :f1, :f4, :f1)
      assert_include screen.to_s, "b0", message
    end
  end

  test "a scroll asked for while covered holds" do
    both do |screen, message|
      screen.press(:tab, :f1, :f3, :f1)
      assert_include screen.to_s, "b29", message
    end
  end

  test "another widget asked for during the dialog is shown" do
    both do |screen, message|
      screen.press(:tab, :page_down, :f1, :f2, :f1)
      assert screen.app.focused?(:b1), message
      assert_match(/b1 /, screen.to_s, message)
    end
  end

  test "coming back to the row by Tab shows it" do
    both do |screen, message|
      screen.press(:tab, :shift_tab, :down, :down)
      screen.press(:tab)
      assert_include screen.to_s, "b0", message
    end
  end

  test "the focus asked for during the dialog is shown though it left the list before" do
    app = Kudamono.app do
      state open: false
      on(:f1) { state.open = !state.open }
      on(:f2) { focus :b0 }
      on(:f3) { focus :out }
      view do
        overlay grow: 1 do
          vertical do
            vertical(name: :l, scroll: true, height: 2) { 9.times { |i| button("b#{i}", name: :"b#{i}") { nil } } }
            button("out", name: :out) { nil }
          end
          button("ok", name: :ok) { nil } if state.open
        end
      end
    end
    screen = start(app, width: 12, height: 3)
    screen.press(:tab, :f1, :f1, :f3)
    screen.app.scroll(:l, :end)
    screen.deliver.press(:f1, :f2, :f1)
    assert screen.app.focused?(:b0)
    assert_include screen.to_s, "b0"
  end

  test "a tall input that was scrolled within stays there" do
    screen = start(width: 10, height: 3) do
      state open: false, x: "1\n2\n3\n4\n5\n6"
      on(:f1) { state.open = !state.open }
      view do
        overlay grow: 1 do
          vertical(name: :l, scroll: true) { input :x, multiline: true }
          button("ok", name: :ok) { nil } if state.open
        end
      end
    end
    before = screen.press(:tab, :page_down).to_s
    screen.press(:f1, :f1)
    assert_equal before, screen.to_s
  end
end

class RefocusTest < AppTestCase
  # A list of an input or a button, then 0 to 8, which has the focus and was scrolled.
  def scrolled_away(by: :end, count: false, nested: false, button: false, in_view: false)
    app = Kudamono.app do
      state v: ""
      on(:esc) { focus :v }
      on(:f1) { focus :missing }
      view do
        first = -> { button ? self.button("go", name: :v) { nil } : input(:v) }
        rows = lambda do
          vertical(name: :l, scroll: true, height: 3, count: (10 if count)) do |index|
            next index.zero? ? first.call : label(index - 1) if count

            first.call
            9.times { |i| label i }
          end
        end
        if nested
          vertical(name: :outer, scroll: true, height: 3) do
            rows.call
            5.times { |i| label "o#{i}" }
          end
        else
          rows.call
        end
        focus :v if in_view
      end
    end
    screen = start(app, width: 9, height: 3)
    screen.press(:tab) until screen.app.focused?(:v)
    screen.app.scroll(:outer, by) if nested
    screen.app.scroll(:l, by)
    screen.deliver
  end

  def shown(screen) = screen.to_s.split("\n").map(&:strip)

  # The widget, then the two rows that fit under it.
  def assert_back(screen) = assert_equal(%w[0 1], shown(screen).drop(1))

  test "focus on the widget that has it already brings it back into sight" do
    [{}, { button: true }, { nested: true }].each do |options|
      screen = scrolled_away(**options)
      assert_not_include shown(screen), "0", options.inspect
      assert_back(screen.press(:esc))
    end
  end

  test "so does a counted list, while the row is still built" do
    screen = scrolled_away(by: 1, count: true)
    assert_true screen.app.focused?(:v)
    assert_equal %w[0 1 2], shown(screen)
    assert_back(screen.press(:esc))
  end

  test "a view that asks for the focus in every build leaves the user free to scroll" do
    screen = scrolled_away(in_view: true)
    assert_equal %w[6 7 8], shown(screen)
    assert_equal %w[6 7 8], shown(screen.deliver)
  end

  test "tab to the widget that has the focus, and a request that can't be had, move nothing" do
    %i[tab f1].each do |key|
      assert_equal %w[6 7 8], shown(scrolled_away.press(key)), key.inspect
    end
  end
end
