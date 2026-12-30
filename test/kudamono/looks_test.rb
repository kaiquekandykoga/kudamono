# frozen_string_literal: true

require "app_helper"

class LooksTest < AppTestCase
  test "style_at shows strike, the kind of an underline and its colour, theme names included" do
    screen = start do
      theme alert: :red
      view do
        label "a", strike: true, underline: :curly, underline_colour: :alert
        label [["b", { underline: :dotted, underline_colour: :alert }]]
        label "\e[9;4:5;58:5:3mc"
      end
    end
    assert_equal [true, :curly, :red], screen.style_at("a").to_h.values_at(:strike, :underline, :underline_colour)
    assert_equal [:dotted, :red], screen.style_at("b").to_h.values_at(:underline, :underline_colour)
    assert_equal [true, :dashed, 3], screen.style_at("c").to_h.values_at(:strike, :underline, :underline_colour)
  end

  test "strike is for the text and not the space around it" do
    screen = start do
      view { label "a", strike: true, bg: :blue, width: 3 }
    end
    assert screen.style_at(0, 0).strike
    assert_false screen.style_at(2, 0).strike
  end

  test "a struck or underlined space at the end of a printed line counts as seen" do
    { strike: "9", underline: "4" }.each do |look, code|
      canvas = Kudamono::Canvas.new(4, 1)
      canvas.write(0, 0, "a ", Kudamono::Style.new(look => true))
      assert_equal ["\r\e[0;#{code}ma \e[0m"], canvas.printed, look.to_s
    end
  end

  test "the canvas writes underlines as the terminal can show them" do
    canvas = Kudamono::Canvas.new(1, 1)
    canvas.write(0, 0, "a", Kudamono::Style.new(underline: :curly, underline_colour: :red))
    assert_include canvas.diff(nil, underlines: true), "\e[0;4:3;58:5:1ma"
    assert_include canvas.diff(nil), "\e[0;4ma"
    assert_include canvas.printed(underlines: true).first, "\e[0;4:3;58:5:1ma"
    painter = Kudamono::Painter.new(inline: false, colours: :full, underlines: true)
    assert_include painter.paint(canvas, Kudamono::Rect.new(0, 0, 1, 1), ""), "\e[0;4:3;58:5:1ma"
  end
end
