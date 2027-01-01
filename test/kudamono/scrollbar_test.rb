# frozen_string_literal: true

require "app_helper"

class ScrollbarTest < AppTestCase
  # A list of `count` rows with a scrollbar, on 6 columns.
  def list(count, height: 4, **options)
    app = Kudamono.app do
      state count: count
      view do
        vertical(name: :list, scroll: true, scrollbar: true, grow: 1, **options) do
          state.count.times { |i| label "r#{i}" }
        end
      end
    end
    start(app, width: 6, height: height)
  end

  def column(screen, x = 5) = screen.to_s.split("\n", -1).map { |row| row[x] || " " }.join

  test "without a border the last column has a dim track and a thumb, only when the content doesn't fit" do
    screen = list(8)
    assert_equal "┃┃││", column(screen)
    assert screen.style_at(5, 3).dim
    assert_false screen.style_at(5, 0).dim
    screen.press(:end)
    assert_equal "││┃┃", column(screen)
    screen.state.count = 4
    screen.deliver
    assert_equal "    ", column(screen)
  end

  test "the column is kept while the content fits, so that nothing reflows" do
    screen = start(width: 6, height: 3) do
      view do
        vertical(name: :list, scroll: true, scrollbar: true) { label "abcdef", wrap: :ellipsis }
      end
    end
    assert_equal "abcd…", screen.to_s.split("\n").first
  end

  test "the natural width includes the column" do
    screen = start(width: 9, height: 1) do
      view do
        horizontal do
          vertical(name: :list, scroll: true, scrollbar: true) { label "ab" }
          label "|"
        end
      end
    end
    assert_equal "ab |", screen.to_s
  end

  test "with a border the thumb goes over the right line and takes no room" do
    screen = list(4, height: 4, border: :single)
    assert_equal ["┌────┐", "│r0  ┃", "│r1  │", "└────┘"], screen.to_s.split("\n")
    assert_false screen.style_at(5, 2).dim
  end

  test "a thick border has a block for its thumb" do
    screen = list(4, height: 4, border: :thick)
    assert_equal "┓█┃┛", column(screen)
  end

  test "the thumb is at the top or the bottom only when the list is" do
    screen = list(100, height: 5)
    assert_equal "┃││││", column(screen)
    screen.press(:down)
    assert_equal "│┃│││", column(screen)
    screen.press(:end)
    assert_equal "││││┃", column(screen)
    screen.press(:up)
    assert_equal "│││┃│", column(screen)
  end

  test "a list that is scrolled by scroll_to has one too" do
    screen = start(width: 6, height: 2) do
      view do
        vertical(scroll_to: 3, scrollbar: true) { 4.times { |i| label "r#{i}" } }
      end
    end
    assert_equal ["r2   │", "r3   ┃"], screen.to_s.split("\n")
  end

  test "rows that are not built count as a row and the gap each" do
    screen = start(width: 6, height: 4) do
      view do
        vertical(count: 1000, name: :list, scroll: true, scrollbar: true, gap: 1) { |i| label "r#{i}" }
      end
    end
    assert_equal "┃│││", column(screen)
    screen.press(:end)
    assert_equal "│││┃", column(screen)
    assert_include screen.to_s, "r999"
    screen.press(:home, :page_down)
    assert_equal "│┃││", column(screen)
  end

  test "a list that nothing scrolls shows its top, as when the selection is none" do
    [{}, { scroll_to: nil }].each do |options|
      screen = start(width: 6, height: 2) do
        view do
          vertical(scrollbar: true, **options) { 4.times { |i| label "r#{i}" } }
        end
      end
      assert_equal ["r0   ┃", "r1   │"], screen.to_s.split("\n"), options.inspect
    end
  end

  test "a counted list that nothing scrolls shows its top too" do
    screen = start(width: 6, height: 3) do
      view do
        vertical(count: 100, name: :list, scroll_to: nil, scrollbar: true) { |i| label "r#{i}" }
      end
    end
    assert_equal ["r0   ┃", "r1   │", "r2   │"], screen.to_s.split("\n")
  end

  test "a list can lose its selection and get one again" do
    screen = start(width: 6, height: 2) do
      state selected: 3
      on("n") { state.selected = state.selected ? nil : 3 }
      view do
        vertical(name: :list, scroll_to: state.selected, scrollbar: true) { 4.times { |i| label "r#{i}" } }
      end
    end
    assert_equal ["r2   │", "r3   ┃"], screen.to_s.split("\n")
    screen.press("n")
    assert_equal ["r0   ┃", "r1   │"], screen.to_s.split("\n")
    screen.press("n")
    assert_equal ["r2   │", "r3   ┃"], screen.to_s.split("\n")
  end

  test "scrollbar is true or false" do
    app = Kudamono.app do
      view { vertical(scrollbar: 1) { label "a" } }
    end
    assert_raise(ArgumentError) { start(app) }
  end

  test "hidden, tiny and covered lists are drawn without trouble" do
    [[1, 1], [2, 2], [3, 8]].each do |width, height|
      screen = start(width: width, height: height) do
        view do
          overlay do
            vertical(name: :list, scroll: true, scrollbar: true, border: :single) { 9.times { label "a" } }
            vertical(name: :other, scroll: true, scrollbar: true, height: 0) { label "b" }
            vertical(name: :third, scroll: true, scrollbar: true) { 9.times { label "c" } }
          end
        end
      end
      screen.press(:down, :end)
      screen.click(0, 0)
    end
  end

  # 40 rows on 6 columns and 10 rows, with what the list is clicked and dragged noted.
  def mouse_list(**options)
    app = Kudamono.app do
      state seen: []
      view do
        keys = { click: ->(i) { state.seen << i }, drag: ->(x, y) { state.seen << [x, y] } }
        vertical(name: :list, scroll: true, scrollbar: true, grow: 1, keys: keys, **options) do
          40.times { |i| label "r#{i}" }
        end
      end
    end
    start(app, width: 6, height: 10)
  end

  def top(screen) = screen.to_s[/r(\d+)/, 1].to_i

  test "dragging the thumb moves the list with the pointer" do
    screen = mouse_list
    screen.drag([5, 0], [5, 4])
    assert_equal 17, top(screen)
    screen.drag([5, 4], [5, 99])
    assert_equal 30, top(screen)
    screen.drag([5, 9], [0, -3])
    assert_equal 0, top(screen)
    assert_equal [], screen.state.seen
  end

  test "the thumb is held where it was pressed" do
    screen = mouse_list
    screen.drag([5, 1], [5, 1])
    assert_equal 0, top(screen)
    screen.press(:down, :down, :down, :down, :down)
    screen.drag([5, 2], [5, 2])
    assert_equal 5, top(screen)
    screen.press(:home)
    screen.drag([5, 1], [5, 5])
    assert_equal 17, top(screen)
  end

  test "a press on the track goes a page that way, and is no click or drag of the list" do
    screen = mouse_list
    screen.click(5, 9)
    assert_equal 9, top(screen)
    screen.drag([5, 9], [5, 8])
    assert_equal 18, top(screen)
    screen.click(5, 0)
    assert_equal 9, top(screen)
    assert_equal [], screen.state.seen
  end

  test "the thumb over a border can be dragged too" do
    screen = mouse_list(border: :single)
    screen.drag([5, 1], [5, 8])
    assert_equal 32, top(screen)
    assert_equal [], screen.state.seen
  end

  test "a press elsewhere is a click and a drag of the list as ever" do
    screen = mouse_list
    screen.drag([5, 0], [5, 0])
    screen.drag([4, 2], [4, 3])
    assert_equal [2, [4, 3]], screen.state.seen
  end

  test "a list of a huge count can be dragged to its end" do
    screen = start(width: 6, height: 10) do
      view do
        vertical(count: 1000, name: :list, scroll: true, scrollbar: true) { |i| label "r#{i}" }
      end
    end
    screen.drag([5, 0], [5, 9])
    assert_include screen.to_s, "r999 "
    screen.drag([5, 9], [5, 0])
    assert_equal 0, top(screen)
  end

  def clickable
    app = Kudamono.app do
      state got: []
      view do
        vertical(keys: { double_click: ->(i) { state.got << [:outer, i] } }) do
          names = %i[click double_click right_click middle_click]
          keys = names.to_h { |name| [name, ->(i) { state.got << [name, i] }] }
          vertical(name: :list, scroll: true, scrollbar: true, keys: keys, height: 3) do
            8.times { |i| label "r#{i}" }
          end
          button("other") { nil }
        end
      end
    end
    start(app, width: 6, height: 4)
  end

  test "no click of any kind on the bar runs the keys: of the list or around it" do
    %i[click double_click right_click middle_click].each do |press|
      ui = clickable
      ui.public_send(press, 5, 2)
      assert_equal [], ui.state.got, press.to_s
    end
  end

  test "a right click on the bar still focuses the list, and a double click on a row still counts" do
    ui = clickable
    ui.press(:tab)
    ui.right_click(5, 2)
    assert ui.app.focused?(:list)
    ui.double_click(0, 1)
    assert_equal [[:click, 1], [:click, 1], [:double_click, 1]], ui.state.got
  end

  test "the bar of a list that doesn't scroll takes no clicks, so they go on" do
    ui = start(width: 6, height: 2) do
      state got: []
      view do
        vertical(scrollbar: true, keys: { right_click: ->(i) { state.got << i } }) { 4.times { |i| label "r#{i}" } }
      end
    end
    ui.right_click(5, 0)
    assert_equal [nil], ui.state.got
  end
end
