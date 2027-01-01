# frozen_string_literal: true

require "widget_helper"
require "app_helper"

# The dim rest of a suggested text after what has been typed.
class InputSuggestTest < AppTestCase
  COMMANDS = ["git commit -m", "git status", "docker ps"].freeze

  APP = Kudamono.app do
    state line: ""
    view { input :line, suggest: COMMANDS }
  end

  private

  def typed(text, *keys, app: APP, width: 20)
    ui = start(app, width: width)
    ui.type(text)
    ui.press(*keys)
  end

  def row(ui) = ui.to_s.lines.first.to_s.rstrip

  def suggesting(suggest, text, *keys, width: 20)
    app = Kudamono.app do
      state line: ""
      view { input :line, suggest: suggest }
    end
    typed(text, *keys, app: app, width: width)
  end

  public

  test "the rest of the first longer match is drawn dim after the value" do
    ui = typed("git ")
    assert_equal "git commit -m", row(ui)
    assert_false ui.style_at(3, 0).dim
    assert_true ui.style_at(5, 0).dim
    assert_equal "git ", ui.state.line
  end

  test "the cursor is on the first glyph of the rest" do
    ui = typed("git ")
    assert_true ui.style_at(4, 0).reverse
  end

  test "a single string is a suggestion too, and a match as long as the value is none" do
    assert_equal "hello", row(suggesting("hello", "he"))
    assert_equal "hello", row(suggesting("hello", "hello"))
    assert_equal "he", row(suggesting("xhe", "he"))
    assert_equal "ab", row(suggesting(["ab", "abc"], "a"))
    assert_equal "abc", row(suggesting(["ab", "abc"], "ab"))
  end

  test "nothing is shown for an empty value, a cursor elsewhere or a selection" do
    assert_equal "", row(typed(""))
    assert_equal "git ", "#{row(typed("git ", :left))} "
    assert_equal "git", row(typed("git", :shift_left))
  end

  test "nothing is shown without focus or in a masked input" do
    app = Kudamono.app do
      state first: "", line: "gi"
      view do
        input :first
        input :line, suggest: "git"
      end
    end
    assert_equal "gi", start(app).to_s.lines[1].rstrip
    masked = Kudamono.app do
      state line: ""
      view { input :line, suggest: "git", mask: "*" }
    end
    assert_equal "**", row(typed("gi", app: masked))
  end

  test "right, ctrl_f, end and ctrl_e at the end accept it all as one step" do
    %i[right ctrl_f end ctrl_e].each do |key|
      ui = typed("git s", key)
      assert_equal "git status", ui.state.line, key.to_s
      assert_equal "git s", ui.press(:ctrl_underscore).state.line, key.to_s
    end
  end

  test "the same keys move as usual when the cursor is not at the end" do
    assert_equal "git", typed("git", :left, :left, :end).state.line
    assert_equal "git", typed("git", :left, :right).state.line
  end

  test "ctrl_right, alt_right and alt_f accept one word" do
    %i[ctrl_right alt_right alt_f].each do |key|
      ui = typed("git", key)
      assert_equal "git commit", ui.state.line, key.to_s
      assert_equal "git commit -m", ui.press(key).state.line, key.to_s
      assert_equal "git commit", ui.press(:ctrl_underscore).state.line, key.to_s
    end
  end

  test "it is cleaned like other text" do
    ui = suggesting("a\e[31mb\nc\td\a", "a", :right)
    assert_equal "ab c d", ui.state.line
  end

  test "a suggestion doesn't split a grapheme cluster" do
    assert_equal "e", row(suggesting("e\u0301t", "e"))
    assert_equal "a\u{1F468}", row(suggesting("a\u{1F468}\u200D\u{1F469}", "a\u{1F468}"))
  end

  test "it counts for the natural width" do
    app = Kudamono.app do
      state line: ""
      view do
        horizontal do
          input :line, suggest: "abcdef"
          label "|"
        end
      end
    end
    assert_equal "abcdef |", row(typed("ab", app: app))
    assert_equal "|", row(typed("", app: app)).strip
  end

  test "a wide glyph under the cursor is kept in sight" do
    ui = suggesting("abcde\u6F22x", "abcde", width: 6)
    assert_equal "bcde\u6F22", row(ui)
  end

  test "clicking on it puts the cursor at the end" do
    ui = typed("git ")
    ui.click(8, 0)
    ui.type("x")
    assert_equal "git x", ui.state.line
  end

  test "nil, false and an empty array are none" do
    [nil, false, []].each do |none|
      assert_equal "a", row(suggesting(none, "a")), none.inspect
    end
  end

  test "anything but strings is refused, and so is multiline" do
    [3, :git, ["a", 3], { "a" => 1 }].each do |wrong|
      assert_raise(ArgumentError, wrong.inspect) do
        Kudamono::Widgets::Input.new(:line, state: { line: "" }, memory: {}, suggest: wrong)
      end
    end
    assert_raise(ArgumentError) do
      Kudamono::Widgets::MultilineInput.new(:line, state: { line: "" }, memory: {}, suggest: "a")
    end
  end

  test "a decomposed suggestion matches typed text, which is composed" do
    ui = suggesting(["cafe\u0301 noir"], "café")
    assert_equal "café noir", row(ui)
    assert_equal "café noir", ui.press(:end).state.line
  end

  test "a decomposed value matches a composed suggestion, and keeps its own form" do
    app = Kudamono.app do
      state line: "cafe\u0301"
      view { input :line, suggest: "café noir" }
    end
    ui = start(app)
    assert_equal "cafe\u0301 noir", row(ui)
    assert_equal "cafe\u0301 noir", ui.press(:end).state.line
  end

  test "the rest that is accepted keeps the suggestion's own clusters" do
    ui = suggesting(["cafe\u0301 ame\u0301ricain"], "café", :end)
    assert_equal "café ame\u0301ricain", ui.state.line
  end

  test "an accent is not matched by its bare letter" do
    assert_equal "cafe", row(suggesting(["cafe\u0301 noir"], "cafe"))
  end
end
