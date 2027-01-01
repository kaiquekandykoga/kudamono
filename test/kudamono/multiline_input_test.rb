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

  # An empty input of several rows with a placeholder, and a "-" below it.
  def hinted(placeholder, rows: nil, grow: 0, height: 5)
    start(width: 10, height: height) do
      state body: ""
      view do
        input :body, multiline: true, placeholder: placeholder, height: rows, grow: grow
        label "-"
      end
    end
  end

  test "with more rows the placeholder keeps its line breaks and wraps" do
    assert_equal ["say", "more", "", "-", ""], screen(hinted("say\nmore", rows: 3))
    assert_equal ["a long", "placeholde", "r text", "", "-"], screen(hinted("a long placeholder text", grow: 1))
  end

  test "the rows cut the rest of the placeholder off" do
    assert_equal ["1", "2", "-", ""], screen(hinted("1\n2\n3", rows: 2, height: 4))
  end

  test "a placeholder of several rows is dim, with the cursor on its first cell" do
    ui = hinted("say\nmore", rows: 2)
    assert ui.style_at("ay").dim
    assert ui.style_at("more").dim
    assert ui.style_at(0, 0).reverse
    assert_false ui.style_at(0, 1).reverse
    assert hinted("\nmore", rows: 2).style_at(0, 0).reverse
  end

  def beside(placeholder, **options)
    start(width: 20, height: 3) do
      state body: ""
      view do
        horizontal do
          input :body, multiline: true, placeholder: placeholder, **options
          label "|"
        end
      end
    end
  end

  test "a placeholder of several rows is as wide as its longest line" do
    [{ height: 3 }, { min_height: 2 }].each do |options|
      assert_equal "one   |", screen(beside("one\ntwo\nthree", **options)).first, options.inspect
    end
    assert_equal ["ab       |", "世界世界"], screen(beside("ab\n世界世界", height: 2)).first(2)
  end

  test "a placeholder shown on one row is as wide as all of it" do
    [{}, { height: 1 }, { height: 3, max_height: 1 }].each do |options|
      assert_equal "one two |", screen(beside("one\ntwo", **options)).first, options.inspect
    end
  end

  # Shows rows 6 to 8 and a click on "7", which the cursor is then on.
  def clicked
    ui = editor("1\n2\n3\n4\n5\n6\n7\n8\n9", height: 3)
    ui.press(:up, :up, :up).click("7")
  end

  def rows(ui) = screen(ui).join(" ")

  test "a key that the input does not use leaves the clicked view" do
    assert_equal "6 7 8", rows(clicked.press(:f1))
  end

  test "typing and moving inside the clicked view leave it" do
    ui = clicked
    assert_equal "6 X7 8", rows(ui.type("X"))
    assert_equal "6 X7 8", rows(ui.press(:up))
    assert_equal "6 X7 8", rows(ui.press(:down, :down))
    assert_equal "6 X7 8", rows(ui.press(:left))
  end

  test "the clicked view moves to show a cursor that leaves it" do
    # Above the view and two rows back down, to its last row.
    ui = clicked.press(:up, :up, :up, :up, :down, :down)
    assert_equal "3 4 5", rows(ui)
    assert ui.style_at("5").reverse
    assert_equal "7 8 9", rows(clicked.press(:down, :down))
  end

  test "a clicked view does not stay past the end of a shortened text" do
    ui = editor("1\n2\n3\n4\n5\n6", height: 3)
    ui.press(:up).click("4")
    ui.state.body = "a\nb"
    assert_equal ["a", "b", ""], screen(ui.press(:f1))
  end

  # Shows rows 6 to 8, held by a click after the "6".
  def clicked_above_the_end(**options)
    ui = editor("1\n2\n3\n4\n5\n6\n7\n8", height: 3, **options)
    ui.click(1, 0)
  end

  test "a clicked view does not leave rows after a text deleted to its end" do
    ui = clicked_above_the_end.press(:shift_down, :shift_down, :delete)
    assert_equal ["4", "5", "6"], screen(ui)
  end

  test "a clicked view does not leave rows after the text when it grows taller" do
    ui = clicked_above_the_end(grow: 1).resize(10, 5)
    assert_equal ["4", "5", "6", "7", "8"], screen(ui)
  end

  test "a clicked view keeps the cursor in sight when the size changes" do
    ui = editor("1\n2\n3\n4\n5\n6", height: 3, grow: 1)
    ui.press(:up, :up, :up).click("4")
    ui.resize(10, 2)
    assert_equal ["3", "4"], screen(ui)
    assert ui.style_at("4").reverse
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
    # Shift+Up selects, so with text it stays in the input even on the first row.
    ui.press(:shift_up, :shift_up)
    assert_equal %i[down up down], ui.state.got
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
    assert_equal "a!\nb\tc", ui.state.body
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
  test "a turn of the wheel with no row that way leaves a selection alone" do
    %i[up down].each do |way|
      ui = editor("ab\ncd")
      ui.press(way == :up ? %i[ctrl_home shift_right] : %i[ctrl_end shift_left])
      ui.scroll(0, 0, way)
      assert_equal way == :up ? "a" : "d", ui.press(:ctrl_c).copied, way.to_s
    end
  end

end

class MultilineSelectionTest < WidgetTestCase
  def setup
    @state = Kudamono::State.new(body: "abc\ndef\nghi")
    @memory = {}
    @copied = []
  end

  def input
    node = W::MultilineInput.new(:body, state: @state, memory: @memory, copy: ->(text) { @copied << text })
    node.tap { node.focused = true }
  end

  # Drawn in between, as the rows come from the last draw.
  def press(*keys, width: 8, height: 4)
    keys.map { |key| input.tap { |node| paint(node, width, height) }.handle(key) }.last
  end

  def copied(*keys, **size)
    press(*keys, :ctrl_c, **size)
    @copied.last
  end

  # Reversed cells in brackets; underlined as well, in braces.
  def shown(width = 8, height = 4)
    marks = { [false, false] => "%s", [true, false] => "[%s]", [true, true] => "{%s}" }
    paint(input, width, height).send(:rows).map do |cells|
      runs = cells.chunk { |cell| [cell.style.reverse, cell.style.reverse && cell.style.underline] }
      runs.map { |mark, run| format(marks.fetch(mark), run.map(&:char).join) }.join.rstrip
    end
  end

  test "shift_up and shift_down select by rows, keeping the column" do
    assert_equal "f\ngh", copied(:left, :shift_up)
    press(:down, :end, :left)
    assert_equal "c\ndef\ngh", copied(:shift_up, :shift_up)
  end

  test "shift_up on the first row selects to the start, shift_down on the last to the end" do
    assert_equal "abc\ndef\nghi", copied(:shift_up, :shift_up, :shift_up)
    press(:up, :up, :home, :right)
    assert_equal "bc\ndef\nghi", copied(:shift_down, :shift_down, :shift_down)
    assert_true press(:shift_up, :shift_up)
  end

  test "an empty one leaves shift_up and shift_down" do
    @state.body = ""
    assert_false press(:shift_up)
    assert_false press(:shift_down)
  end

  test "home, end and ctrl_u go by the line, and up ends the selection on the first row too" do
    assert_equal "def", copied(:up, :home, :shift_end)
    assert_equal "de", copied(:left, :shift_home)
    press(:up, :home, :shift_right, :up)
    assert_false press(:ctrl_c)
    press(:down, :end, :shift_home, :ctrl_u)
    assert_equal "abc\n\nghi", @state.body
  end

  test "enter and shift_enter replace the selection with a line break" do
    press(:shift_left, :shift_left, :enter)
    assert_equal "abc\ndef\ng\n", @state.body
    press(:shift_left, :shift_enter)
    assert_equal "abc\ndef\ng\n", @state.body
  end

  test "draws the selection over the rows, a line break as a cell" do
    press(:up, :home, :right, :shift_down)
    assert_equal ["abc", "d[ef ]", "[g]{h}i", ""], shown
  end

  test "shows a selected break on an empty row after a full one, and scrolls" do
    @state.body = "abc\nd"
    press(:shift_home, :shift_up, :shift_up, width: 3)
    assert_equal ["{a}[bc]", "[ ]", "[d]", ""], shown(3)
    assert_equal ["{a}[bc]", "[ ]"], shown(3, 2)
    press(:right, :up, :up, :home, :shift_down, :shift_down, :shift_right, width: 3)
    assert_equal ["[ ]", "[d]{ }"], shown(3, 2)
  end

  test "drag selects across rows, coordinates outside being clamped" do
    node = input
    paint(node, 8, 4)
    node.click(1, 0)
    node.drag(2, 1)
    assert_equal ["a[bc ]", "[de]{f}", "ghi", ""], shown
    node.drag(99, 99)
    assert_equal ["a[bc ]", "[def ]", "[ghi]{ }", ""], shown
    node.click(0, 0)
    assert_equal ["[a]bc", "def", "ghi", ""], shown
  end

  test "a drag does not move the view while the cursor stays in it" do
    @state.body = "1\n2\n3\n4\n5"
    node = input
    paint(node, 4, 3)
    node.click(0, 0)
    assert_equal ["[3]", "4", "5"], shown(4, 3)
    node = input
    paint(node, 4, 3)
    node.drag(1, 1)
    assert_equal ["[3 ]", "[4]{ }", "5"], shown(4, 3)
  end
end

class MultilineViewHoldTest < AppTestCase
  def editor
    start(width: 5, height: 3) do
      state body: (1..9).to_a.join("\n")
      view { input :body, multiline: true }
    end
  end

  def rows(ui) = ui.to_s.split.join(" ")

  test "up keeps the rows until the cursor passes the top one, and down likewise" do
    ui = editor
    assert_equal "7 8 9", rows(ui)
    2.times { assert_equal "7 8 9", rows(ui.press(:up)) }
    assert_equal "6 7 8", rows(ui.press(:up))
    assert ui.style_at(1, 0).reverse
    2.times { assert_equal "6 7 8", rows(ui.press(:down)) }
    assert_equal "7 8 9", rows(ui.press(:down))
  end
end

class MultilineTabTest < AppTestCase
  def editor(text, sent: [])
    start(width: 10, height: 4) do
      state body: text
      view { input(:body, multiline: true) { |value| sent << value } }
    end
  end

  test "editing keeps the tabs of the text" do
    ui = editor("a\tb\n\tc").type("z")
    assert_equal "a\tb\n\tcz", ui.state.body
    assert_equal "a\tb\n\tc", ui.press(:backspace).state.body
    assert_equal "a\tb\n\tcz", ui.press(:ctrl_underscore).state.body
  end

  test "a tab is drawn as one space, and a line can break after it" do
    assert_equal ["a b", " c"], editor("a\tb\n\tc").to_s.split("\n").first(2)
    assert_equal ["abcdef", "ghijk"], editor("abcdef\tghijk").to_s.split("\n").first(2).map(&:rstrip)
    assert_not_include editor("a\tb").to_s, "\t"
  end

  test "copy, the block on enter and a paste keep tabs" do
    sent = []
    ui = editor("a\tb", sent: sent)
    ui.press(:enter)
    assert_equal ["a\tb"], sent
    ui.press(:shift_home, :ctrl_c)
    assert_equal "a\tb", ui.copied
    assert_equal "\t\tc\n\td", editor("").paste("\t\tc\r\n\td").state.body
  end

  test "a tab typed by a key stays, while other controls still go" do
    assert_equal "\ta", editor("").press("\t\a").type("a").state.body
  end

  test "the cursor stays where it is on a text with tabs" do
    assert_equal "a\t|b", editor("a\tb").press(:left).type("|").state.body
  end

  test "without multiline a tab becomes a space" do
    ui = start { state body: "a\tb"; view { input :body } }
    assert_equal "a bz", ui.type("z").state.body
  end
end

# Dragging above and below the rows shown.
class MultilineDragScrollTest < AppTestCase
  # On the first cell of l1, which is shown with l2 and l3.
  def at_top
    ui = start(width: 10, height: 5) do
      state body: (1..9).map { |number| "l#{number}" }.join("\n")
      view { vertical { label "-"; input :body, multiline: true, height: 3; label "-" } }
    end
    ui.press(*[:up] * 8, :home)
  end

  def move_to(ui, x, y) = ui.send(:send_keys, [Kudamono::Keys::Mouse.new(:drag, x, y)])

  test "a drag below the bottom goes to the row after the last one shown" do
    ui = at_top
    ui.drag([0, 1], [0, 4])
    assert_equal "l1\nl2\nl3\n", ui.press(:ctrl_c).copied
    ui = at_top
    ui.drag([0, 1], [0, 4])
    move_to(ui, 0, 4)
    assert_equal "l1\nl2\nl3\nl4\n", ui.press(:ctrl_c).copied
  end

  test "a drag above the top goes to the row before the first one shown" do
    ui = at_top.press(*[:down] * 8, :home)
    # Shows l7 to l9.
    ui.drag([0, 3], [0, 0])
    assert_equal "l6\nl7\nl8\n", ui.press(:ctrl_c).copied
    ui = at_top
    ui.drag([0, 3], [0, 0])
    assert_equal "l1\nl2\n", ui.press(:ctrl_c).copied
  end
end

# Up and Down with Shift and Ctrl or Alt.
class MultilineModifiedRowsTest < AppTestCase
  def editor(text = "abc\ndef\nghi")
    start(width: 8, height: 4) { state body: text; view { input :body, multiline: true } }.press(:up, :left, :left)
  end

  test "ctrl or alt with shift_up and shift_down select by rows" do
    %i[ctrl_shift_up alt_shift_up].each do |key|
      assert_equal "bc\nd", editor.press(key, :ctrl_c).copied, key.to_s
    end
    %i[ctrl_shift_down alt_shift_down].each do |key|
      assert_equal "ef\ng", editor.press(key, :ctrl_c).copied, key.to_s
    end
  end

  test "it takes them when it would use them" do
    %i[ctrl_shift_up alt_shift_up ctrl_shift_down alt_shift_down].each do |key|
      { "abc" => true, "" => false }.each do |text, taken|
        node = Kudamono::Widgets::MultilineInput.new(:body, state: Kudamono::State.new(body: text), memory: {})
        assert_equal taken, node.takes?(key), "#{key} #{text.inspect}"
      end
    end
  end
end

# Home and End with Ctrl, which go to the ends of the whole text.
class MultilineTextEndsTest < AppTestCase
  def editor
    start(width: 8, height: 4) { state body: "abc\ndef\nghi"; view { input :body, multiline: true } }.press(:up, :left)
  end

  test "ctrl_home and ctrl_end go to the start and end of the text" do
    assert_equal "|abc\ndef\nghi", editor.press(:ctrl_home).type("|").state.body
    assert_equal "abc\ndef\nghi|", editor.press(:ctrl_end).type("|").state.body
  end

  test "ctrl_shift_home and ctrl_shift_end select to them" do
    assert_equal "abc\nde", editor.press(:ctrl_shift_home, :ctrl_c).copied
    assert_equal "f\nghi", editor.press(:ctrl_shift_end, :ctrl_c).copied
  end

  test "a one line input leaves ctrl_home and ctrl_end, which fall back to home and end" do
    node = Kudamono::Widgets::Input.new(:body, state: Kudamono::State.new(body: "abc"), memory: {})
    %i[ctrl_home ctrl_end].each do |key|
      assert_false node.takes?(key), key.to_s
      assert_false node.handle(key), key.to_s
    end
  end
end

# Dragging past the right edge, to where a row ends.
class MultilineDragRightTest < AppTestCase
  def copied_by_drag(text, from: [0, 0], to: [7, 0])
    ui = start(width: 8, height: 4) do
      state body: text
      view { horizontal { input :body, multiline: true, width: 5; label "|" } }
    end
    ui.drag(from, to)
    ui.press(:ctrl_c).copied
  end

  test "a drag past the right edge selects to the end of a soft wrapped row" do
    assert_equal "abcde", copied_by_drag("abcdefghij")
    assert_equal "漢字", copied_by_drag("漢字漢字")
  end

  test "a drag past the right edge stops before a line break, and at the end of the text" do
    assert_equal "ab", copied_by_drag("ab\ncd")
    assert_equal "abcde", copied_by_drag("abcde\nfg")
    assert_equal "cd", copied_by_drag("ab\ncd", from: [0, 1], to: [7, 1])
  end
end
