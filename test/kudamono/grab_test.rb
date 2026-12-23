# frozen_string_literal: true

require "app_helper"

# A widget that takes drags itself, such as an input that selects with them.
class DragStub < Kudamono::Widgets::Focusable
  def initialize(key, got:, takes: true)
    super(key)
    @got = got
    @takes = takes
  end

  def drag(x, y)
    @got << [:widget, x, y]
    @takes
  end

  private

  def content_width(_max) = 4
  def content_height(_width) = 1
end

class GrabTest < AppTestCase
  def panes
    Kudamono.app do
      state split: 8
      view do
        horizontal keys: { drag: ->(x, _) { state.split = x } } do
          label "left", width: state.split
          label "|right"
        end
      end
    end
  end

  test "dragging on a layout calls its :drag with the pointer's cell in it, anywhere" do
    ui = start(panes)
    ui.drag("|", [12, 0])
    assert_equal 12, ui.state.split
    assert_include ui.to_s, "left        |right"
    ui.drag("left", [3, 4])
    assert_equal 3, ui.state.split
  end

  def recorder(&view)
    Kudamono.app do
      state got: [], shift: 0, named: true, gone: false, dialog: false
      instance_variable_set(:@body, view)
      view(&view)
    end
  end

  def boxed
    recorder do
      label "title"
      label "", height: state.shift
      vertical border: :single, width: 10, height: 4, keys: { drag: ->(x, y) { state.got << [x, y] } } do
        label "grip"
      end
    end
  end

  test "the cell is counted from the layout's top left as it is now, also beyond it" do
    ui = start(boxed, height: 10)
    ui.drag("grip", [0, 0])
    ui.drag("grip", [15, 9])
    assert_equal [[0, -1], [15, 8]], ui.state.got
    ui.state.got.clear
    ui.drag("grip", [3, 3])
    ui.state.shift = 2
    ui.deliver
    ui.press(:x)
    ui.drag("grip", [3, 3])
    assert_equal [[3, 2], [3, 0]], ui.state.got
  end

  test "drags go on to the layout until the next press" do
    ui = start(boxed, height: 10)
    ui.click("grip")
    ui.drag("title", "grip")
    assert_equal [], ui.state.got
  end

  def motion(ui, action, x, y)
    ui.instance_variable_get(:@runtime).press(Kudamono::Keys::Mouse.new(action, x, y))
  end

  test "the layout is found by name when it has moved in the tree, else by its place" do
    app = recorder do
      label "new" if state.got.any?
      vertical name: (:box if state.named), keys: { drag: ->(x, y) { state.got << [x, y] } } do
        label "grip"
      end
    end
    ui = start(app)
    motion(ui, :click, 0, 0)
    motion(ui, :drag, 1, 0)
    motion(ui, :drag, 1, 1)
    assert_equal [[1, 0], [1, 0]], ui.state.got

    ui = start(app)
    ui.state.named = false
    ui.deliver
    motion(ui, :click, 0, 0)
    motion(ui, :drag, 1, 0)
    motion(ui, :drag, 1, 1)
    assert_equal [[1, 0]], ui.state.got
  end

  test "a row of a counted list is found by its index among all" do
    app = Kudamono.app do
      state got: [], at: 50
      view do
        vertical count: 100, scroll_to: state.at do |index|
          horizontal(keys: { drag: ->(x, _) { state.got << [index, x]; state.at += 1 } }) { label "row #{index}" }
        end
      end
    end
    ui = start(app)
    ui.drag("row 48", [2, 0])
    motion(ui, :drag, 3, 0)
    assert_equal [[48, 2], [48, 3]], ui.state.got
  end

  test "the innermost layout with a :drag takes it, and one that lost it does nothing" do
    app = recorder do
      vertical keys: { drag: -> { state.got << :outer } } do
        vertical keys: ({ drag: -> { state.got << :inner; state.gone = true } } unless state.gone) do
          label "in"
        end
        label "out"
      end
    end
    ui = start(app)
    ui.drag("out", "in")
    ui.drag("in", "out")
    motion(ui, :drag, 0, 0)
    assert_equal %i[outer inner], ui.state.got
  end

  test "procs, lambdas, symbols and methods take as many of the two as they can" do
    app = Kudamono.app do
      state got: []
      define_method(:moved) { |x, y| state.got << [:symbol, x, y] }
      define_method(:column) { |x| state.got << [:method, x] }
      view do
        vertical(keys: { drag: proc { |x| state.got << [:proc, x] } }) { label "a" }
        vertical(keys: { drag: -> { state.got << :lambda } }) { label "b" }
        vertical(keys: { drag: :moved }) { label "c" }
        vertical(keys: { "drag" => method(:column) }) { label "d" }
      end
    end
    ui = start(app)
    %w[a b c d].each { |text| ui.drag(text, [1, 0]) }
    assert_equal [[:proc, 1], :lambda, [:symbol, 1, -2], [:method, 1]], ui.state.got
  end

  test "a press that starts a drag is still a click" do
    app = recorder do
      horizontal(keys: { drag: ->(x, _) { state.got << x } }) { button("Go") { state.got << :go } }
    end
    ui = start(app)
    ui.drag("Go", [2, 0])
    assert_equal [:go, 2], ui.state.got
  end

  test "a widget that takes the drag keeps it from the layouts, and is found again" do
    got = []
    takes = true
    app = Kudamono.app do
      view do
        label "row #{got.size}"
        horizontal keys: { drag: ->(x, _) { got << [:layout, x] } } do
          label "  "
          kudamono.add(DragStub.new(:stub, got: got, takes: takes))
        end
      end
    end
    ui = start(app)
    motion(ui, :click, 3, 1)
    motion(ui, :drag, 9, 3)
    motion(ui, :drag, 0, 0)
    assert_equal [[:widget, 9, 3], [:widget, 0, 0]], got
    got.clear
    takes = false
    ui.deliver
    motion(ui, :click, 3, 1)
    motion(ui, :drag, 9, 3)
    assert_equal [[:widget, 9, 3], [:layout, 9]], got
  end

  test "a drag doesn't reach what an overlay covers" do
    app = recorder do
      overlay grow: 1 do
        vertical(keys: { drag: -> { state.got << :under } }) { button("Under") { state.dialog = true } }
        vertical(width: 6, height: 1, keys: { drag: -> { state.got << :dialog } }) { button("OK") { nil } } if state.dialog
      end
    end
    ui = start(app)
    ui.drag("Under", [0, 4])
    assert_equal [], ui.state.got
    ui.drag([0, 4], "OK")
    ui.drag("OK", [0, 4])
    assert_equal [:dialog], ui.state.got
  end

  test "screen.drag takes texts or cells, the one to move to also off the screen" do
    ui = start(boxed, height: 10)
    ui.drag("grip", [-2, 40])
    ui.drag([1, 2], "title")
    assert_equal [[-2, 39], [0, -1]], ui.state.got
    assert_raise(ArgumentError) { ui.drag([0, 40], "title") }
    assert_raise(ArgumentError) { ui.drag("grip", "nowhere") }
    assert_raise(ArgumentError) { ui.drag("grip", [1]) }
  end
end
