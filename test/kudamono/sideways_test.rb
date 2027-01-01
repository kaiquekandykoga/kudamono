# frozen_string_literal: true

require "app_helper"

class SidewaysTest < AppTestCase
  LINE = "abcdefghijklmnopqrstuvwxyz"

  # A label of 26 columns in a horizontal of 10.
  def wide(**options)
    app = Kudamono.app do
      state pressed: [], by: nil
      on(:left, :right, :home, :end) { |key| state.pressed << key }
      on("s") { scroll(:x, state.by) }
      view do
        horizontal(scroll: true, name: :x, **options) { label LINE, wrap: false }
      end
    end
    start(app, width: 10, height: 3)
  end

  def seen(screen) = screen.to_s.split("\n").first

  def scrolled(screen, by)
    screen.state.by = by
    screen.press("s")
    seen(screen)
  end

  test "arrows move it four columns and home and end go to the ends" do
    screen = wide
    assert_equal "abcdefghij", seen(screen)
    screen.press(:right)
    assert_equal "efghijklmn", seen(screen)
    screen.press(:right, :left)
    assert_equal "efghijklmn", seen(screen)
    screen.press(:end)
    assert_equal "qrstuvwxyz", seen(screen)
    assert_equal [], screen.state.pressed
    screen.press(:right, :end)
    screen.press(:home, :left, :home)
    assert_equal "abcdefghij", seen(screen)
    assert_equal %i[right end left home], screen.state.pressed
  end

  test "scroll moves it by name, by columns or to an end" do
    screen = wide
    assert_equal "efghijklmn", scrolled(screen, :right)
    assert_equal "ghijklmnop", scrolled(screen, 2)
    assert_equal "cdefghijkl", scrolled(screen, :left)
    assert_equal "abcdefghij", scrolled(screen, -10)
    assert_equal "qrstuvwxyz", scrolled(screen, :end)
    assert_equal "abcdefghij", scrolled(screen, :home)
    [:down, :page_up, :sideways, 1.5, "right"].each do |move|
      assert_raise(ArgumentError, move.inspect) { screen.app.scroll(:x, move) }
    end
  end

  test "a move is refused by the kind of layout that has the name, and waits for one not built" do
    app = Kudamono.app do
      view { vertical(scroll: true, name: :list, height: 1) { label "a\nb" } }
    end
    screen = start(app)
    assert_raise(ArgumentError) { screen.app.scroll(:list, :right) }
    assert_raise(ArgumentError) { screen.app.scroll(:list, :left) }
    app = Kudamono.app do
      state shown: false
      view { horizontal(scroll: true, name: :x) { label LINE, wrap: false } if state.shown }
    end
    screen = start(app, width: 10, height: 1)
    screen.app.scroll(:x, :right)
    screen.app.scroll(:x, :up)
    screen.state.shown = true
    screen.deliver
    # The first draw only settles where it is.
    assert_equal "efghijklmn", screen.to_s
  end

  test "it needs a name, and scroll: takes true, false or nil" do
    [{ scroll: true }, { scroll: :end, name: :x }, { scroll: 1, name: :x }].each do |options|
      app = Kudamono.app do
        view { horizontal(**options) { label "a" } }
      end
      assert_raise(ArgumentError, options.inspect) { start(app) }
    end
    [false, nil].each do |scroll|
      start(Kudamono.app { view { horizontal(scroll: scroll) { label "a" } } })
    end
  end

  test "the sideways wheel moves it eight columns, under the pointer" do
    screen = wide
    screen.scroll(0, 0, :right)
    assert_equal "ijklmnopqr", seen(screen)
    screen.scroll(9, 0, :right)
    assert_equal "qrstuvwxyz", seen(screen)
    screen.scroll(0, 0, :left)
    assert_equal "ijklmnopqr", seen(screen)
    screen.scroll(0, 2, :left)
    assert_equal "ijklmnopqr", seen(screen)
  end

  test "the sideways wheel is never offered to keys:, the focused widget or on" do
    app = Kudamono.app do
      state text: "ab", pressed: []
      on(:left, :right) { |key| state.pressed << key }
      on { |key| state.pressed << key }
      view do
        horizontal(keys: { %i[left right] => ->(key) { state.pressed << key } }) do
          input :text
        end
      end
    end
    screen = start(app)
    screen.scroll(0, 0, :left)
    screen.scroll(0, 0, :right)
    screen.type("c")
    assert_equal "abc", screen.state.text
    assert_equal ["c"].grep(Symbol), screen.state.pressed
  end

  test "it keeps its place by name between builds" do
    screen = wide
    screen.press(:right)
    screen.press(:x)
    screen.deliver
    assert_equal "efghijklmn", seen(screen)
  end

  test "children keep their natural widths, and growing ones share what is left" do
    screen = start(width: 10, height: 1) do
      view do
        horizontal(scroll: true, name: :x) do
          label "ab", wrap: false
          label "c", grow: 1
          label "|"
        end
      end
    end
    assert_equal "abc      |", screen.to_s
  end

  test "an endless width is the visible one" do
    screen = start(width: 6, height: 1) do
      view do
        horizontal(scroll: true, name: :x) do
          label "a", width: Float::INFINITY, align: :right
          label "bcd"
        end
      end
    end
    assert_equal "     a", screen.to_s
    screen.press(:end)
    assert_equal "  abcd", screen.to_s
  end

  test "wide characters cut at either edge leave a space" do
    screen = start(width: 5, height: 1) do
      view { horizontal(scroll: true, name: :x) { label "a漢字漢字", wrap: false } }
    end
    assert_equal "a漢字", screen.to_s
    screen.press(:right)
    assert_equal " 漢字", screen.to_s
  end

  test "it scrolls both ways around a list that scrolls" do
    app = Kudamono.app do
      view do
        horizontal(scroll: true, name: :wide, grow: 1) do
          vertical(scroll: true, name: :log, grow: 1) do
            9.times { |i| label "#{i} #{LINE}", wrap: false }
          end
        end
      end
    end
    screen = start(app, width: 10, height: 3)
    screen.press(:tab)
    screen.press(:down, :right)
    assert_equal ["cdefghijkl"] * 3, screen.to_s.split("\n")
    screen.press(:left, :down)
    assert_equal ["2 abcdefgh", "3 abcdefgh", "4 abcdefgh"], screen.to_s.split("\n")
    screen.press(:end)
    assert_equal ["6 abcdefgh", "7 abcdefgh", "8 abcdefgh"], screen.to_s.split("\n")
    screen.press(:end)
    assert_equal "stuvwxyz", screen.to_s.split("\n").first[2..]
    screen.scroll(0, 0, :left)
    screen.scroll(0, 0, :up)
    rows = screen.to_s.split("\n")
    assert_equal ["ijklmnopqr"] * 3, rows
  end

  # Three buttons of 8 columns and an input, in 10 columns.
  def row(**options)
    app = Kudamono.app do
      state text: "", other: ""
      view do
        horizontal(scroll: true, name: :x, **options) do
          button("aaaa", name: :a) { }
          button("bbbb", name: :b) { }
          button("cccc", name: :c) { }
          input :text, width: 30, placeholder: "p"
        end
      end
    end
    start(app, width: 10, height: 1)
  end

  test "the widget that gets the focus is scrolled into sight" do
    screen = row
    assert_equal "[ aaaa ][ ", screen.to_s.ljust(10)
    screen.press(:tab, :tab, :tab)
    assert_equal " ][ cccc ]", screen.to_s
    screen.press(:shift_tab)
    assert_equal "[ bbbb ][ ", screen.to_s.ljust(10)
    screen.app.focus(:a)
    screen.deliver
    assert_equal "[ aaaa ][ ", screen.to_s.ljust(10)
  end

  test "the cursor of an input edited inside is scrolled into sight" do
    screen = row
    screen.app.focus(:text)
    screen.deliver
    # The input starts at column 24 and is wider than the area.
    screen.type("0123456789abcdefghij")
    assert_match(/j\z/, screen.to_s.rstrip)
    screen.press(:home)
    assert_equal "0123456789", screen.to_s
  end

  test "it stays where the user left it while the focus stays" do
    screen = row
    screen.press(:right)
    assert_equal "aa ][ bbbb", screen.to_s
    screen.deliver
    assert_equal "aa ][ bbbb", screen.to_s
  end

  test "a click in an input does not move it" do
    screen = row
    screen.scroll(0, 0, :right)
    screen.scroll(0, 0, :right)
    screen.scroll(0, 0, :right)
    screen.click(5, 0)
    before = screen.to_s
    screen.deliver
    assert_equal before, screen.to_s
  end

  # A list far wider than the area, scrolled eight columns to the right.
  def scrolled_log
    app = Kudamono.app do
      view do
        horizontal(scroll: true, name: :w) do
          vertical(scroll: true, scrollbar: true, name: :log) do
            9.times { |i| label "#{i} #{LINE}", wrap: false }
          end
        end
      end
    end
    start(app, width: 10, height: 3).tap { |screen| screen.scroll(0, 0, :right) }
  end

  test "a click in a wider widget does not move it" do
    screen = scrolled_log
    screen.click(3, 1)
    assert_equal :log, screen.app.kudamono.focus
    assert_equal "ghijklmnop", seen(screen)
  end

  test "dragging the scrollbar of a wider list does not move it" do
    screen = scrolled_log
    screen.scroll(0, 0, :right)
    screen.scroll(0, 0, :right)
    screen.scroll(0, 0, :right)
    before = screen.to_s.split("\n")
    assert_equal "┃", before.first[-1]
    screen.drag([9, 0], [9, 2])
    after = screen.to_s.split("\n")
    assert_equal :log, screen.app.kudamono.focus
    assert_equal "┃", after.last[-1]
    assert_equal before.first[0, 5].sub("0", "6"), after.first[0, 5]
  end

  test "Tab to a wider widget that is partly in sight leaves it where it is" do
    screen = scrolled_log
    screen.press(:tab)
    assert_equal :log, screen.app.kudamono.focus
    assert_equal "ghijklmnop", seen(screen)
  end

  test "a click on a widget cut off at the edge does not move it" do
    screen = row
    screen.press(:right)
    screen.click(0, 0)
    assert_equal :a, screen.app.kudamono.focus
    assert_equal "aa ][ bbbb", screen.to_s
  end

  test "keys that move it are described by help only when they can" do
    app = Kudamono.app do
      on(:left, help: "back") { }
      on(:right, help: "on") { }
      view do
        horizontal(scroll: true, name: :x, help: { right: "scroll" }) { label "abcdefgh", wrap: false }
        label help.map { |keys, text| "#{keys} #{text}" }.join(",")
      end
    end
    screen = start(app, width: 5, height: 4)
    assert_include screen.to_s, "scrol"
  end

  test "a growing child with an endless minimum width is as wide as the visible area" do
    children = [-> { label "x", grow: 1, min_width: Float::INFINITY },
                -> { grid(columns: 1, grow: 1, min_width: Float::INFINITY) { label "x" } }]
    children.each do |child|
      screen = start(width: 6, height: 1) do
        view do
          horizontal(scroll: true, name: :x) do
            instance_exec(&child)
            label "q"
          end
        end
      end
      assert_equal "x", screen.to_s
      screen.press(:end)
      assert_equal "     q", screen.to_s
    end
  end

  test "endless padding is drawn as it is in a plain horizontal" do
    endless = Float::INFINITY
    boxes = [-> { vertical(padding: endless) { label "x" } },
             -> { vertical(padding: endless, border: :single, title: "t") { label "x" } },
             -> { vertical { grid(columns: 1, padding: endless) { label "x" } } },
             -> { horizontal(border: :single) { overlay(padding: endless) { label "x" } } }]
    boxes.each_with_index do |box, index|
      plain, scrolling = [false, true].map do |scroll|
        start(width: 8, height: 3) do
          view { horizontal(scroll: scroll, name: :h) { instance_exec(&box) } }
        end.to_s
      end
      assert_equal plain, scrolling, index.to_s
    end
  end

  test "it is fine in an overlay, hidden, tiny and in another one" do
    [[1, 1], [3, 2], [12, 3]].each do |width, height|
      screen = start(width: width, height: height) do
        view do
          overlay do
            horizontal(scroll: true, name: :x, border: :single, gap: Float::INFINITY) do
              label "abc"
              horizontal(scroll: true, name: :y) { input :text, width: Float::INFINITY }
            end
            horizontal(scroll: true, name: :z, width: 0) { label "d" }
          end
        end
        state text: ""
      end
      screen.press(:tab, :right, :left, :end, :home)
      screen.scroll(0, 0, :right)
      screen.click(0, 0)
    end
  end

  test "a row inside a list that scrolls follows the focus, and so does the list" do
    app = Kudamono.app do
      view do
        vertical(name: :list, scroll: true, height: 2) do
          4.times do |row|
            horizontal(scroll: true, name: :"row#{row}") do
              3.times { |i| button("#{row}#{i}xx", name: :"b#{row}#{i}") { } }
            end
          end
        end
      end
    end
    screen = start(app, width: 8, height: 2)
    screen.app.focus(:b32)
    screen.deliver
    assert_equal ["[ 20xx ]", "[ 32xx ]"], screen.to_s.split("\n")
    screen.app.focus(:b30)
    screen.deliver
    assert_equal ["[ 20xx ]", "[ 30xx ]"], screen.to_s.split("\n")
  end

  test "a layer that covers it and goes leaves it where it was" do
    app = Kudamono.app do
      state dialog: false
      view do
        overlay do
          horizontal(scroll: true, name: :x) do
            button("aaaa", name: :a) { }
            button("bbbb", name: :b) { }
          end
          button("ok", name: :ok) { } if state.dialog
        end
      end
    end
    screen = start(app, width: 8, height: 1)
    screen.app.focus(:b)
    screen.deliver
    screen.scroll(0, 0, :left)
    screen.state.dialog = true
    screen.deliver
    screen.state.dialog = false
    screen.deliver
    assert_equal :b, screen.app.kudamono.focus
    assert_equal "[ aaaa ]", screen.to_s
  end

  test "a child far wider than any screen is only painted where it shows" do
    screen = start(width: 4, height: 3) do
      view do
        horizontal(scroll: true, name: :x) do
          vertical(width: 10**15, border: :single, bg: :blue) { label "a" }
        end
      end
    end
    assert_equal ["┌───", "│a", "└───"], screen.to_s.split("\n")
    screen.press(:end)
    assert_equal ["───┐", "   │", "───┘"], screen.to_s.split("\n")
  end

  def cursor_in(text, multiline: false)
    app = Kudamono.app do
      state q: text
      view { horizontal(name: :h, scroll: true) { input(:q, multiline: multiline) } }
    end
    screen = start(app, width: 8, height: 2)
    screen.app.focus(:q)
    screen.deliver
    screen.press(:ctrl_home) if multiline
    screen.press(:home, *[:right] * 7)
  end

  test "all of a wide character under the cursor of a wider input comes into sight" do
    [false, true].each do |multiline|
      screen = cursor_in("abcdef漢字漢字", multiline: multiline)
      assert_equal "cdef漢字", seen(screen), multiline.to_s
      assert screen.style_at("字").reverse, multiline.to_s
    end
  end

  test "the end of a row of a wider input is a column wide, whatever is on the next row" do
    screen = cursor_in("abcdefg\n漢字漢字漢字", multiline: true)
    assert_equal "abcdefg", seen(screen).rstrip
  end

  def typing
    app = Kudamono.app do
      state q: "abcdefghijklmnopqrst"
      view { horizontal(name: :h, scroll: true) { input(:q) } }
    end
    screen = start(app, width: 30, height: 1)
    screen.app.focus(:q)
    screen.deliver
  end

  test "the cursor in sight stays in sight when the terminal gets narrower" do
    screen = typing.resize(12, 1)
    assert_equal "jklmnopqrst", seen(screen).rstrip
    assert screen.style_at(11, 0).reverse
  end

  test "a focused widget in sight stays in sight when the terminal gets narrower" do
    screen = row.resize(40, 1)
    screen.app.focus(:c)
    screen.deliver.resize(10, 1)
    assert_equal " ][ cccc ]", seen(screen)
  end

  test "a narrower terminal leaves what the user scrolled away from out of sight" do
    screen = typing.resize(12, 1)
    screen.scroll(0, 0, :left)
    screen.scroll(0, 0, :left)
    assert_equal "abcdefghijkl", seen(screen)
    screen.resize(11, 1)
    assert_equal "abcdefghijk", seen(screen)
  end
end
