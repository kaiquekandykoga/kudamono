# frozen_string_literal: true

require "widget_helper"
require "app_helper"

class MultilineInputTest < AppTestCase
  private

  # An app with one multi-line input, showing what is in the state.
  def editor(text = "", width: 10, height: 5, **options)
    ui = start(width: width, height: height) do
      state body: text
      view { input :body, multiline: true, **options }
    end
    ui
  end

  def screen(ui) = ui.to_s.split("\n", -1).map(&:rstrip)

  public

  test "line breaks in the state are line breaks on the screen" do
    assert_equal ["ab", "", "cd", "", ""], screen(editor("ab\n\ncd", height: 5))
  end

  test "without multiline a newline shows as a space, also with nil and false" do
    [nil, false].each do |off|
      ui = start(width: 10, height: 2) do
        state body: "a\nb"
        view { input :body, multiline: off }
      end
      assert_equal ["a b", ""], screen(ui), off.inspect
    end
  end

  test "text is soft wrapped to the width" do
    assert_equal ["one two", "three", "", ""], screen(editor("one two three", width: 9, height: 4))
  end

  test "natural height is the number of rows, and width the longest line plus one" do
    ui = start(width: 20, height: 6) do
      state body: "abcd\nef"
      view do
        horizontal do
          input :body, multiline: true
          label "|"
        end
        label "-"
      end
    end
    assert_equal ["abcd |", "ef", "-", "", "", ""], screen(ui)
  end

  test "an empty one takes one row and shows the placeholder on it" do
    ui = start(width: 12, height: 3) do
      state body: ""
      view do
        input :body, multiline: true, placeholder: "say\nmore"
        label "-"
      end
    end
    assert_equal ["say more", "-", ""], screen(ui)
  end

  test "height limits the rows, and focus scrolls them to the cursor's" do
    text = "1\n2\n3\n4"
    assert_equal ["3", "4", "-"], screen(start(width: 5, height: 3) do
      state body: text
      view do
        input :body, multiline: true, height: 2
        label "-"
      end
    end)
  end

  test "without focus it shows the top" do
    ui = start(width: 6, height: 3) do
      state body: "1\n2\n3\n4"
      view do
        button("go", name: :go) { nil }
        input :body, multiline: true, height: 2
      end
      on(:f1) { focus :go }
    end
    ui.press(:tab)
    assert_equal ["[ go ]", "3", "4"], screen(ui)
    ui.press(:f1)
    assert_equal ["[ go ]", "1", "2"], screen(ui)
  end

  test "grow fills what is left" do
    ui = start(width: 5, height: 4) do
      state body: "1\n2\n3\n4\n5"
      view do
        input :body, multiline: true, grow: 1
        label "-"
      end
    end
    assert_equal ["3", "4", "5", "-"], screen(ui)
  end

  test "mask hides everything but the line breaks" do
    assert_equal ["•••", "••", ""], screen(editor("a b\ncd", height: 3, mask: true))
  end

  test "draws the cursor on its row, on the character or the free cell" do
    node = Kudamono::Widgets::MultilineInput.new(:body, state: Kudamono::State.new(body: "ab\ncd"), memory: {})
    node.focused = true
    canvas = Kudamono::Canvas.new(5, 2)
    node.render(canvas, Kudamono::Rect.new(0, 0, 5, 2))
    assert_match(/cd\e\[0;[\d;]*7[\d;]*m /, canvas.diff(nil))
  end

  test "works inside an overlay" do
    ui = start(width: 8, height: 4) do
      state body: "a\nb"
      view do
        overlay do
          label "xxxxxxxx"
          vertical(border: :single) { input :body, multiline: true }
        end
      end
    end
    assert_equal ["xx┌──┐xx", "  │a │", "  │b │", "  └──┘"], screen(ui)
  end

  test "wide characters are never cut" do
    assert_equal ["世界", "世界", "", ""], screen(editor("世界世界", width: 5, height: 4))
    assert_equal ["", "", ""], screen(editor("世界", width: 1, height: 3))
  end

  # Where a typed "|" lands after the keys.
  def landing(text, *keys, **options)
    ui = editor(text, **options)
    ui.press(*keys).type("|").state.body
  end

  test "enter breaks the line without a block" do
    %i[enter alt_enter shift_enter].each do |key|
      ui = editor.type("a").press(key).type("b")
      assert_equal "a\nb", ui.state.body, key.to_s
    end
  end

  test "with a block enter runs it, and alt_enter and shift_enter break the line" do
    ui = start do
      state body: "", sent: []
      view { input(:body, multiline: true) { |value| state.sent += [value] } }
    end
    ui.type("a").press(:alt_enter).type("b").press(:shift_enter).type("c").press(:enter)
    assert_equal ["a\nb\nc"], ui.state.sent
    assert_equal "a\nb\nc", ui.state.body
    ui.press(:ctrl_enter)
    assert_equal 2, ui.state.sent.size
  end

  test "up and down move by a row, soft wrapped rows too" do
    assert_equal "one |two three", landing("one two three", :left, :up, width: 9)
    assert_equal "ab|c\ndef", landing("abc\ndef", :left, :up)
    assert_equal "abc\nde|f", landing("abc\ndef", :left, :up, :down)
  end

  test "keeps the wanted column over short rows until another key moves or edits" do
    text = "abcdef\nx\nghijkl"
    assert_equal "abcd|ef\nx\nghijkl", landing(text, :left, :left, :up, :up)
    assert_equal "abcdef\nx\nghij|kl", landing(text, :left, :left, :up, :up, :down, :down)
    assert_equal "a|bcdef\nx\nghijkl", landing(text, :left, :left, :up, :left, :right, :up)
  end

  test "editing forgets the wanted column" do
    ui = editor("abcdef\nx\nghijkl").press(:left, :left, :up).type("y").press(:up).type("|")
    assert_equal "ab|cdef\nxy\nghijkl", ui.state.body
  end

  test "a change of the text by the app forgets the wanted column and goes to the end" do
    ui = editor("abcdef\nx\nghijkl").press(:left, :left, :up)
    ui.state.body = "abcdef\nxy"
    ui.deliver.press(:up).type("|")
    assert_equal "ab|cdef\nxy", ui.state.body
  end

  test "up on the first row and down on the last go on to the bindings" do
    ui = start do
      state body: "a\nb", got: []
      view { input :body, multiline: true }
      on(:up, :down) { |key| state.got += [key] }
    end
    ui.press(:down, :up, :up, :down, :down)
    assert_equal %i[down up down], ui.state.got
    # Shift+Up moves up a row like Up, and on the first one reaches the binding as Up.
    ui.press(:shift_up, :shift_up)
    assert_equal %i[down up down up], ui.state.got
  end

  test "rows are the lines of the text when it was never drawn" do
    memory = {}
    state = Kudamono::State.new(body: "abc def ghi\nxy")
    node = Kudamono::Widgets::MultilineInput.new(:body, state: state, memory: memory)
    node.handle(:up)
    node.handle("|")
    assert_equal "ab|c def ghi\nxy", state.body
  end

  test "a resize between keys changes the rows" do
    ui = editor("one two three", width: 20)
    assert_equal "one two three|", ui.press(:up).type("|").state.body
    ui = editor("one two three", width: 20)
    ui.resize(9, 5).press(:up).type("|")
    assert_equal "one t|wo three", ui.state.body
  end

  test "left, right, word moves, backspace and delete cross line breaks" do
    assert_equal "ab|\ncd", landing("ab\ncd", :left, :left, :left)
    assert_equal "ab\n|cd", landing("ab\ncd", :left, :left, :left, :right)
    assert_equal "|ab\ncd", landing("ab\ncd", :alt_b, :alt_b)
    assert_equal "ab\ncd|", landing("ab\ncd", :alt_b, :alt_b, :alt_f, :alt_f)
    assert_equal "ab|cd", landing("ab\ncd", :left, :left, :backspace)
    assert_equal "ab|cd", landing("ab\ncd", :left, :left, :left, :delete)
    assert_equal "|", landing("ab\ncd", :ctrl_w, :ctrl_w)
  end

  test "home, end and ctrl_u stay on the line of the text" do
    text = "one two\nthree four\nfive"
    %i[home ctrl_a].each do |key|
      assert_equal "one two\n|three four\nfive", landing(text, :up, key, width: 6, height: 9), key.to_s
    end
    %i[end ctrl_e].each do |key|
      assert_equal "one two|\nthree four\nfive", landing(text, :up, :up, key, width: 20), key.to_s
    end
    assert_equal "one two\n|\nfive", landing(text, :up, :ctrl_u, height: 9)
    assert_equal "a\n|", landing("a\n", :ctrl_u)
  end

  test "a paste keeps its line breaks, those at the end too" do
    ui = editor.paste("a\r\nb\n\n")
    assert_equal "a\nb\n\n", ui.state.body
  end

  test "the state is not altered except by an edit, and then has plain line breaks" do
    ui = editor("a\r\nb\tc").press(:left, :up)
    assert_equal "a\r\nb\tc", ui.state.body
    ui.type("!")
    assert_equal "a!\nb c", ui.state.body
  end

  test "empty, only newlines, combining characters and emoji" do
    assert_equal "|", landing("", :up, :down, :home, :end, :backspace, :delete)
    assert_equal "\n|\n", landing("\n\n", :up)
    assert_equal "👨‍👩‍👧|e\u0301\n世", landing("👨‍👩‍👧e\u0301\n世", :up)
    assert_equal "世|界\nab", landing("世界\nab", :up)
  end

  test "keys do nothing to it without focus" do
    ui = start do
      state body: "a\nb", other: ""
      view do
        input :other
        input :body, multiline: true
      end
    end
    ui.press(:up, :enter).type("z")
    assert_equal "a\nb", ui.state.body
  end
end
