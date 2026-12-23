# frozen_string_literal: true

require "app_helper"

class ThemeTest < AppTestCase
  test "a theme name stands for its colour in fg and bg of any widget" do
    screen = start(height: 6) do
      theme accent: :cyan, muted: :bright_black, danger: "#ff5f5f"
      state name: "n"
      view do
        vertical(bg: :muted) { label "a", fg: :accent }
        horizontal(bg: :accent, height: 1) { label "b", fg: :danger, bg: :muted }
        grid(bg: :danger, columns: 1) { label "c" }
        overlay(bg: :accent) { label "d" }
        button("e", fg: :danger) { quit }
        input :name, fg: :accent
      end
    end
    assert_equal :cyan, screen.style_at("a").fg
    assert_equal :bright_black, screen.style_at(19, 0).bg
    assert_equal :cyan, screen.style_at(19, 1).bg
    assert_equal "#ff5f5f", screen.style_at("b").fg
    assert_equal :bright_black, screen.style_at("b").bg
    assert_equal "#ff5f5f", screen.style_at(19, 2).bg
    assert_equal :cyan, screen.style_at(19, 3).bg
    assert_equal "#ff5f5f", screen.style_at("[").fg
    assert_equal :cyan, screen.style_at("n").fg
  end

  test "spans and draw take theme names" do
    screen = start do
      theme accent: :cyan, muted: 240
      view do
        label ["a", ["b", { fg: :accent, bg: :muted }]]
        draw(height: 1, bg: :muted) { |area| area.write(0, 0, "c", fg: :accent) }
      end
    end
    assert_equal [:cyan, 240], screen.style_at("b").to_h.values_at(:fg, :bg)
    assert_equal [:cyan, 240], screen.style_at("c").to_h.values_at(:fg, :bg)
    assert_nil screen.style_at("a").fg
  end

  test "a theme name wins over a built in colour, but not in ANSI colours" do
    screen = start do
      theme red: "#ff5f5f"
      view { label ["a", ["b", { fg: :red }], "\e[31mc"], fg: :red }
    end
    assert_equal "#ff5f5f", screen.style_at("a").fg
    assert_equal "#ff5f5f", screen.style_at("b").fg
    assert_equal :red, screen.style_at("c").fg
  end

  test "a name without a colour is the terminal's own, also in a span and a write" do
    screen = start do
      theme plain: nil
      theme :light, accent: :blue
      view do
        label ["a", ["b", { fg: :plain }], ["c", { fg: :accent }]], fg: :green, bg: :accent
        draw(height: 1, fg: :green) { |area| area.write(0, 0, "d", fg: :accent) }
      end
    end
    assert_equal :green, screen.style_at("a").fg
    %w[b c d].each { |char| assert_nil screen.style_at(char).fg, char }
    assert_nil screen.style_at("a").bg
  end

  test "the colours of the background are on top of the general ones" do
    screen = start do
      theme accent: :cyan, muted: 240
      theme :light, accent: :blue
      theme :dark, muted: 250
      view { label "a", fg: :accent, bg: :muted }
    end
    assert_equal [:cyan, 250], screen.style_at("a").to_h.values_at(:fg, :bg)
  end

  test "later declarations win, and subclasses inherit and override them" do
    base = Kudamono.app do
      theme one: :red, two: :red
      theme two: :green
      view { label ["a", ["b", { fg: :two }], ["c", { fg: :three }]], fg: :one }
    end
    child = Class.new(base) { theme one: :blue, three: :white }
    screen = start(child)
    assert_equal %i[blue green white], %w[a b c].map { |char| screen.style_at(char).fg }
    assert_raise_message("unknown colour :three") { start(base) }
  end

  test "an unknown name is still an unknown colour" do
    assert_raise_message("unknown colour :accnt") do
      start do
        theme accent: :cyan
        view { label "a", fg: :accnt }
      end
    end
  end

  test "a theme takes only :light or :dark and colours that fg takes" do
    assert_raise_message("theme takes :light or :dark, not :blue") { Kudamono.app { theme :blue } }
    assert_raise_message("unknown colour :accent") { Kudamono.app { theme accent: :cyan, other: :accent } }
    assert_raise_message("unknown colour false") { Kudamono.app { theme accent: false } }
    assert_raise_message('unknown colour "red"') { Kudamono.app { theme accent: "red" } }
  end

  test "changing a declared string later does not matter" do
    colour = +"#ff0000"
    app = Kudamono.app do
      theme accent: colour
      view { label "a", fg: :accent }
    end
    colour.replace("#00ff00")
    assert_equal "#ff0000", start(app).style_at("a").fg
  end

  test "draw refuses a theme option" do
    assert_raise_message("unknown option :theme") do
      start { view { draw(theme: 1) { |_| nil } } }
    end
  end

  def shade_app
    Kudamono.app do
      theme :light, shade: :white
      theme :dark, shade: :black
      view { label "a", fg: :shade }
    end
  end

  test "tests run on a dark background unless told otherwise" do
    assert_equal :black, Kudamono::Testing.start(shade_app).style_at("a").fg
    assert_equal :white, Kudamono::Testing.start(shade_app, background: :light).style_at("a").fg
  end

  test "a test's background is :light or :dark" do
    assert_raise_message("background is :light or :dark, not :blue") do
      Kudamono::Testing.start(shade_app, background: :blue)
    end
  end
end
