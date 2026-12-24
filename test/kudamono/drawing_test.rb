# frozen_string_literal: true

require "widget_helper"
require "app_helper"

class DrawingTest < WidgetTestCase
  def drawing(**options, &block) = W::Drawing.new(block, **options)

  def style(**options) = Kudamono::Style.new(**options)

  # What is painted, `node` going at `rect` in a canvas of `width` by `height`.
  def painted(node, rect, width: 6, height: 3)
    canvas = Kudamono::Canvas.new(width, height)
    node.render(canvas, Kudamono::Rect.new(*rect))
    canvas
  end

  def shown(...) = painted(...).to_s.split("\n", -1)

  test "the block writes cells counted from the top left of the widget" do
    node = drawing { |area| area.write(1, 1, "ab") }
    assert_equal ["", "  ab", ""], shown(node, [1, 0, 4, 3])
  end

  test "the area has the size the widget got" do
    sizes = []
    node = drawing { |area| sizes << [area.width, area.height] }
    painted(node, [0, 0, 5, 2])
    painted(node, [0, -4, 9, 20])
    assert_equal [[5, 2], [9, 20]], sizes
  end

  test "what is outside the widget is clipped" do
    node = drawing do |area|
      area.write(-2, 0, "abcdefg")
      area.write(0, -1, "no")
      area.write(0, 2, "no")
      area.write(9, 0, "no")
      area.write(-1, 1, "\u6F22x\u5B57")
    end
    assert_equal ["", " cde", "  x"], shown(node, [1, 1, 3, 2])
  end

  test "coordinates may be floats, which are floored, and ones that are no number draw nothing" do
    node = drawing do |area|
      area.write(1.9, 0.5, "a")
      area.write(-0.5, 1, "bc")
      [Float::NAN, Float::INFINITY, -Float::INFINITY].each do |odd|
        area.write(odd, 0, "no")
        area.write(0, odd, "no")
      end
      area.write(10**30, 0, "no")
      area.write(-10**30, 0, "no\u6F22")
    end
    assert_equal [" a", "c", ""], shown(node, [0, 0, 6, 3])
  end

  test "a coordinate that is not a number is refused" do
    error = assert_raise(ArgumentError) { painted(drawing { |area| area.write("1", 0, "a") }, [0, 0, 3, 1]) }
    assert_equal "invalid x \"1\"", error.message
  end

  test "text is cleaned and stays on its row, and write returns nil" do
    returned = :unset
    node = drawing { |area| returned = area.write(0, 0, "a\nb\e[31m\ac") }
    assert_equal ["a bc", "", ""], shown(node, [0, 0, 6, 3])
    assert_nil returned
  end

  test "the given style goes on top of the widget's, false turning off" do
    node = drawing(fg: :red, bold: true) do |area|
      area.write(0, 0, "a")
      area.write(1, 0, "b", fg: :green, underline: true)
      area.write(2, 0, "c", bold: false, fg: false)
      area.write(3, 0, "d", fg: nil)
    end
    row = painted(node, [0, 0, 4, 1], width: 4, height: 1)
    assert_equal [style(fg: :red, bold: true), style(fg: :green, bold: true, underline: true), style,
                  style(fg: :red, bold: true)], (0..3).map { |x| row.style_at(x, 0) }
  end

  test "unknown styles and colours are refused" do
    { { colour: :red } => "unknown style :colour", { fg: :mauve } => "unknown colour :mauve" }.each do |styles, message|
      node = drawing { |area| area.write(9, 9, "a", **styles) }
      assert_equal message, assert_raise(ArgumentError) { painted(node, [0, 0, 3, 1]) }.message
    end
  end

  test "a background or reverse fills the area first" do
    [{ bg: :blue }, { reverse: true }].each do |options|
      canvas = painted(drawing(**options) { |area| area.write(0, 0, "a") }, [1, 0, 2, 2])
      [[1, 0], [2, 0], [1, 1], [2, 1]].each { |x, y| assert_equal style(**options), canvas.style_at(x, y) }
      assert_equal style, canvas.style_at(0, 0)
    end
  end

  test "a widget with no size or out of sight does not run the block" do
    node = drawing { flunk "ran" }
    [[0, 0, 0, 2], [0, 0, 3, 0], [0, 3, 3, 1], [0, -2, 3, 2], [6, 0, 3, 1], [-3, 0, 3, 1]].each do |rect|
      assert_nothing_raised(rect.inspect) { painted(node, rect) }
    end
    canvas = Kudamono::Canvas.new(6, 3)
    canvas.clip(Kudamono::Rect.new(0, 0, 2, 3)) { node.render(canvas, Kudamono::Rect.new(2, 0, 2, 1)) }
  end

  test "it has no natural size, and takes the one it is given" do
    node = drawing { nil }
    assert_equal [0, 0], [node.natural_width(9), node.natural_height(9)]
    node = drawing(width: 4, height: 2) { nil }
    assert_equal [4, 2], [node.natural_width(9), node.natural_height(9)]
  end

  test "it needs a block" do
    error = assert_raise(ArgumentError) { W::Drawing.new(nil) }
    assert_equal "draw needs a block", error.message
  end
end

class DrawWordTest < AppTestCase
  test "draw puts a drawing in the view, run with the app as self" do
    screen = start(width: 6, height: 3) do
      state mark: "x"
      on("y") { state.mark = "y" }
      view do
        label "top"
        draw(grow: 1) { |area| area.write(area.width - 1, area.height - 1, state.mark) }
      end
    end
    assert_equal "top\n\n     x", screen.to_s
    assert_equal "top\n\n     y", screen.press("y").to_s
  end

  test "a symbol block names a method of the app" do
    app = Kudamono.app do
      view { draw(height: 1, &:chart) }

      private

      def chart(area) = area.write(0, 0, "#{area.width}x#{area.height}")
    end
    assert_equal "8x1", start(app, width: 8).to_s.rstrip
  end

  test "draw without a block is refused" do
    error = assert_raise(ArgumentError) { start { view { draw(height: 1) } } }
    assert_equal "draw needs a block", error.message
  end

  test "widget words can't be used inside a draw block" do
    error = assert_raise(Kudamono::Error) { start { view { draw(height: 1) { label "no" } } } }
    assert_equal "widgets can only be used inside view", error.message
  end

  test "after and say can't be used inside a draw block, which is not in the view either" do
    { "after" => proc { after(1) { nil } }, "say" => proc { say "no" } }.each do |word, call|
      app = Kudamono.app { view { draw(height: 1) { instance_exec(&call) } } }
      error = assert_raise(Kudamono::Error) { Kudamono::Testing.start(app, inline: true) }
      assert_equal "#{word} can't be used inside view", error.message
    end
  end

  test "after and say work again once a draw block is over, even one that raised" do
    app = Kudamono.app do
      state fail: false
      on("f") { state.fail = true }
      on("a") { after(1) { say "later" } }
      view { draw(height: 1) { raise "boom" if state.fail } }
    end
    screen = Kudamono::Testing.start(app, inline: true)
    assert_raise(RuntimeError) { screen.press("f") }
    screen.state.fail = false
    screen.press("a").advance(1)
    assert_equal "later", screen.said
  end

  test "a drawing scrolled partly out of sight has the size of all of it" do
    screen = start(width: 8, height: 3) do
      view do
        vertical(scroll_to: 1) do
          draw(height: 4) { |area| area.height.times { |y| area.write(0, y, "#{y}/#{area.height}") } }
          label "end"
        end
      end
    end
    assert_equal "2/4\n3/4\nend", screen.to_s
  end
end
