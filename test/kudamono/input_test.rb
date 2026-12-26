# frozen_string_literal: true

require "widget_helper"
require "app_helper"

class InputTest < WidgetTestCase
  def setup
    @state = Kudamono::State.new(draft: "")
    @memory = {}
    @sent = []
  end

  def input(on_enter: ->(value) { @sent << value }, focused: true, **options)
    node = W::Input.new(:draft, state: @state, memory: @memory, on_enter: on_enter, **options)
    node.focused = focused
    node
  end

  def press(*keys) = keys.map { |key| input.handle(key) }.last

  # Plain text of the row with the cursor cell wrapped in brackets.
  def shown(width = 8, **options)
    out = paint(input(**options), width, 1).diff(nil)
    out.gsub(/\e\[0;[\d;]*7[\d;]*m([^\e]*)/, "[\\1]").gsub(/\e\[[\d;]*[mHJ]/, "").rstrip
  end

  test "types and edits without mutating the old string" do
    original = @state.draft
    press("a", "c", :left, "b")
    assert_equal "abc", @state.draft
    assert_equal "", original
    press(:home, :delete, :end, :backspace)
    assert_equal "b", @state.draft
    press(:ctrl_a, "x", :ctrl_e, "y", :left, :right, "z")
    assert_equal "xbyz", @state.draft
  end

  test "placeholder: false means none" do
    assert_equal "[ ]", shown(placeholder: false)
    assert_equal 1, input(placeholder: false).natural_width(9)
  end

  test "ctrl_u deletes everything before the cursor" do
    press("a", "b", "c", :left, :ctrl_u)
    assert_equal "c", @state.draft
  end

  # Where a typed "|" lands after the keys.
  def landing(*keys, from: "one two-x  three")
    @state.draft = from
    press(*keys, "|")
    @state.draft
  end

  test "ctrl_left, alt_left and alt_b move to the start of the word before" do
    %i[ctrl_left alt_left alt_b].each do |key|
      assert_equal "one two-x  |three", landing(key), key.to_s
      assert_equal "one |two-x  three", landing(key, key), key.to_s
      assert_equal "|one two-x  three", landing(key, key, key, key), key.to_s
    end
  end

  test "ctrl_right, alt_right and alt_f move past the end of the next word" do
    %i[ctrl_right alt_right alt_f].each do |key|
      assert_equal "one| two-x  three", landing(:home, key), key.to_s
      assert_equal "one two-x|  three", landing(:home, key, key), key.to_s
      assert_equal "one two-x  three|", landing(:home, key, key, key, key), key.to_s
    end
    assert_equal "a  |", landing(:home, :ctrl_right, :ctrl_right, from: "a  ")
  end

  test "alt_backspace and ctrl_backspace delete the word before, like ctrl_w" do
    %i[alt_backspace ctrl_backspace].each do |key|
      @state.draft = "one two  "
      assert_true press(key)
      assert_equal "one ", @state.draft
    end
  end

  test "ctrl_w deletes the word before the cursor" do
    @state.draft = "foo bar-baz.rb"
    assert_true press(:ctrl_w)
    assert_equal "foo ", @state.draft
  end

  test "ctrl_w also deletes the whitespace between the word and the cursor" do
    @state.draft = "one two  "
    press(:ctrl_w)
    assert_equal "one ", @state.draft
    @state.draft = "   "
    press(:ctrl_w)
    assert_equal "", @state.draft
  end

  test "ctrl_w treats any Unicode whitespace as a word separator" do
    ["\n", "\u3000"].each do |space|
      @memory.clear
      @state.draft = "one#{space}two#{space}"
      press(:ctrl_w)
      assert_equal "one#{space}", @state.draft, space.inspect
    end
  end

  test "ctrl_w inside a word deletes only the part before the cursor" do
    @state.draft = "one two"
    press(:left, :ctrl_w)
    assert_equal "one o", @state.draft
    press(paste("tw"))
    assert_equal "one two", @state.draft
  end

  test "ctrl_w at the start or in an empty input changes nothing but is consumed" do
    assert_true press(:ctrl_w)
    assert_equal "", @state.draft
    @state.draft = "abc"
    assert_true press(:home, :ctrl_w)
    assert_equal "abc", @state.draft
  end

  test "ctrl_w removes whole graphemes" do
    @state.draft = "a 世界e\u0301👨\u200D👩"
    press(:ctrl_w)
    assert_equal "a ", @state.draft
    @memory.clear
    @state.draft = "x \u0301y"
    press(:ctrl_w)
    assert_equal "", @state.draft
  end

  test "a masked input is one word to delete, so as not to show where its spaces are" do
    %i[ctrl_w alt_backspace ctrl_backspace].each do |key|
      @memory.clear
      @state.draft = "my secret pw"
      input(mask: true).handle(:left)
      input(mask: true).handle(key)
      assert_equal "w", @state.draft, key.to_s
    end
  end

  test "a masked input is one word to move and select by" do
    { %i[ctrl_left alt_left alt_b] => "|my secret pw", %i[ctrl_right alt_right alt_f] => "my secret pw|" }
      .each do |keys, expected|
        keys.each do |key|
          @memory.clear
          @state.draft = "my secret pw"
          [*[:left] * 5, key, "|"].each { |each| input(mask: true).handle(each) }
          assert_equal expected, @state.draft, key.to_s
        end
      end
    { ctrl_shift_left: "_ pw", alt_shift_left: "_ pw", ctrl_shift_right: "my secret_",
      alt_shift_right: "my secret_" }.each do |key, expected|
      @memory.clear
      @state.draft = "my secret pw"
      [*[:left] * 3, key, "_"].each { |each| input(mask: true).handle(each) }
      assert_equal expected, @state.draft, key.to_s
    end
  end

  test "edges are harmless" do
    press(:left, :backspace, :delete, :right, :right)
    assert_equal "", @state.draft
  end

  test "edits whole graphemes" do
    @state.draft = "ae\u0301👨\u200D👩"
    press(:backspace, :backspace)
    assert_equal "a", @state.draft
    press("e", "\u0301", "x")
    assert_equal "ae\u0301x", @state.draft
  end

  test "cursor starts at the end and returns there after outside changes" do
    @state.draft = "abc"
    assert_equal "abc[ ]", shown
    @state.draft = "z"
    press("!")
    assert_equal "z!", @state.draft
  end

  test "cursor is a reversed cell only when focused" do
    @state.draft = "ab"
    press(:left)
    assert_equal "a[b]", shown
    assert_equal "ab", shown(focused: false)
  end

  test "scrolls to keep the cursor visible" do
    @state.draft = "abcdefgh"
    assert_equal "fgh[ ]", shown(4)
    press(:home)
    assert_equal "[a]bcd", shown(4)
  end

  test "scrolls wide characters without splitting them" do
    @state.draft = "世界世界"
    assert_equal "界[ ]", shown(4)
  end

  test "placeholder shows dimmed while empty" do
    assert_equal "[N]ew", shown(placeholder: "New")
    assert_include paint(input(placeholder: "New", focused: false), 8, 1).diff(nil), "\e[0;2mNew"
    assert_equal 4, input(placeholder: "New").natural_width(20)
  end

  test "mask hides the value" do
    @state.draft = "pw"
    assert_equal "••[ ]", shown(mask: true)
    assert_equal "**[ ]", shown(mask: "*")
  end

  test "enter runs the block with the value and is only consumed with one" do
    press("h", "i")
    assert_true press(:enter)
    assert_equal ["hi"], @sent
    assert_false input(on_enter: nil).handle(:enter)
    assert_false press(:tab)
    assert_false press(:ctrl_d)
  end

  test "values with invalid bytes or another encoding are cleaned up" do
    @state.draft = "a\xFF".b
    assert_equal "a\uFFFD[ ]", shown
    press("é")
    assert_equal "a\uFFFDé", @state.draft
  end

  def paste(text) = Kudamono::Keys::Paste.new(text)

  test "a paste is inserted at the cursor, which ends up after it" do
    press("a", "d", :left)
    assert_true press(paste("bc"))
    assert_equal "abcd", @state.draft
    press("!")
    assert_equal "abc!d", @state.draft
  end

  test "a paste loses control characters, has spaces for newlines and never submits" do
    press(paste("a\e[31mb\nc\td\u0007\n"))
    assert_equal "ab c d", @state.draft
    assert_equal [], @sent
  end

  test "a paste drops the line breaks at its end, but no others and no spaces" do
    { "secret\n" => "secret", "secret\r\n" => "secret", "secret\n\r\n\n" => "secret",
      "a\nb \n" => "a b ", "\na" => " a", "a \t" => "a  ", "\n" => "" }.each do |pasted, text|
      @state.draft = ""
      @memory.clear
      press(paste(pasted))
      assert_equal text, @state.draft, pasted.inspect
    end
  end

  test "the cursor of a reversed input is un-reversed" do
    cursor = ->(**options) { paint(input(**options, reverse: true), 6, 1).send(:rows)[0].map { |cell| cell.style.reverse } }
    assert_equal [false, true, true, true, true, true], cursor.call
    @state.draft = "ab"
    assert_equal [true, true, false, true, true, true], cursor.call
    @state.draft = ""
    assert_equal [false, true, true, true, true, true], cursor.call(placeholder: "hint")
  end

  test "a cursor on a zero width cluster is drawn on the next visible glyph" do
    @state.draft = "a\u200Bb"
    press(:home, :right)
    assert_equal "a[b]", shown
    @state.draft = "a\u200B"
    press(:home, :right)
    assert_equal "a[ ]", shown
    @state.draft = "ab\u200B世"
    press(:home, :right, :right)
    assert_equal "b[世]", shown(3)
  end

  test "a placeholder beginning with a zero width cluster still has a cursor" do
    assert_equal "[h]int", shown(placeholder: "\u200Bhint")
  end

  test "a mask with nothing to see still hides the text" do
    @state.draft = "ab"
    ["", "\a", "\u200B", "\e[31m"].each do |mask|
      assert_equal "••[ ]", shown(mask: mask), mask.dump
    end
    assert_equal "**[ ]", shown(mask: "*-")
    assert_equal "**[ ]", shown(mask: "\u200B*")
    assert_equal "ab[ ]", shown(mask: false)
  end

  test "a key that changes nothing leaves the state alone, but is consumed" do
    [nil, 42].each do |value|
      @state.draft = value
      @memory.clear
      [:delete, :end, paste(""), :home, :backspace, :ctrl_u, :ctrl_w].each do |key|
        assert_true press(key), key.inspect
        assert_same value, @state.draft, key.inspect
      end
    end
  end

  test "the cursor still moves when an edit changes nothing" do
    @state.draft = "ab"
    press(:home, paste(""), "x")
    assert_equal "xab", @state.draft
  end

  test "typed text is cleaned like pasted text" do
    press("a", "\u2028", "b")
    assert_not_include @state.draft, "\u2028"
    press("\n")
    assert_not_include @state.draft, "\n"
  end

  test "a paste drops whatever becomes a line break at its end" do
    ["ab\u2028", "ab\u0085", "ab\v\f", "ab\n\e[0m", "ab\u2029\r\n\a"].each do |pasted|
      @state.draft = ""
      @memory.clear
      press(paste(pasted))
      assert_equal "ab", @state.draft, pasted.inspect
    end
  end

  test "drawing measures only what is near the cursor" do
    @state.draft = "a世" * 150_000
    [{}, { mask: true }].each do |options|
      node = input(**options)
      canvas = Kudamono::Canvas.new(40, 1)
      rect = Kudamono::Rect.new(0, 0, 40, 1)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      node.render(canvas, rect)
      node.natural_width(40)
      assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 0.1, options.inspect
      assert_match(/[世•] \z|[世•]\z/, canvas.to_s)
    end
  end

  test "zero width and wide clusters scroll the same from the cursor" do
    @state.draft = "ab\u200B\u200B世\u200Bc\u200B"
    assert_equal "c[ ]", shown(2)
    assert_equal "[ ]", shown(1)
    press(:home)
    shown(3)
    press(*[:right] * 6)
    assert_equal "世[c]", shown(3)
    assert_equal "[c]", shown(2)
  end

  test "a key edits the text the state has now, not the one the input was made with" do
    @state.draft = "old"
    node = input
    node.handle(:home)
    @state.draft = "Q"
    node.handle("x")
    assert_equal "Qx", @state.draft
    @state.draft << "y"
    node.handle("z")
    assert_equal "Qxyz", @state.draft
    @state.draft = "new"
    node.handle(:backspace)
    assert_equal "ne", @state.draft
    @state.draft = "sent"
    node.handle(:enter)
    assert_equal ["sent"], @sent
  end

  test "underlines its text but not the space after it, with a background too" do
    @state[:draft] = "ab"
    node = input(focused: false, underline: true, bg: :red)
    painted = paint(node, 6, 1).diff(nil)
    assert_include painted, "\e[0;4;41mab"
    assert_include painted, "\e[0;41m    "
  end

end

class InputCursorTest < AppTestCase
  PANEL = Kudamono.app do
    state typed: "", open: false
    on(:f1) { state.open = true }
    on(:f2) { state.open = true; state.typed = +"hello" }
    on(:f3) { state.open = true; state.typed = "" }
    on(:f4) { state.typed = "second" }
    on(:f5) { state.open = false }
    on(:f6) { state.typed << "x" }
    on(:f7) { state.typed = state.typed.dup }
    on(:f8) {}
    on(:esc) { state.open = false; state.typed = "" }
    view { input :typed if state.open }
  end

  def panel(*keys) = start(PANEL).press(*keys)

  def typed(*keys) = panel(*keys).state.typed

  test "an input that comes back with other text has the cursor at the end" do
    assert_equal "helloX", typed(:f2, "X")
    assert_equal "helloX", typed(:f3, "a", :esc, :f2, "X")
    assert_equal "helloX", typed(:f2, :left, :left, :esc, :f2, "X")
  end

  test "an input that comes back with the same text has the cursor at the end" do
    assert_equal "helloX", typed(:f2, :home, :f5, :f1, "X")
  end

  test "reassigning the state of a shown input moves the cursor to the end" do
    assert_equal "secondX", typed(:f2, :home, :f4, "X")
  end

  test "changing the state in place moves the cursor to the end" do
    assert_equal "helloxX", typed(:f2, :home, :f6, "X")
    # Now the state string is one the widget assigned itself.
    assert_equal "Zhellox!", typed(:f2, :home, "Z", :f6, "!")
  end

  test "reassigning an equal string leaves the cursor" do
    assert_equal "Xhello", typed(:f2, :home, :f7, "X")
  end

  test "an on(change:) block that rewrites the text moves the cursor to the end" do
    app = Kudamono.app do
      state draft: "bd"
      on(change: :draft) { |value| state.draft = value.upcase }
      view { input :draft }
    end
    assert_equal "BADC", start(app).press(:home, :right, "a", "c").state.draft
  end

  test "an on(change:) block that assigns an equal text leaves the cursor" do
    app = Kudamono.app do
      state draft: "bd"
      on(change: :draft) { |value| state.draft = value.dup }
      view { input :draft }
    end
    assert_equal "bacd", start(app).press(:home, :right, "a", "c").state.draft
  end

  # An input with its cursor after the first of four characters, then lots going on.
  BUSY = Kudamono.app do
    state one: "abcd", two: "", name: "", ticks: 0, asking: false
    on(:f1) {}
    on(:f2) { post { state.ticks += 1 } }
    on(:f3) { state.asking = true }
    every(1) { state.ticks += 1 }
    view do
      overlay do
        vertical do
          label "#{state.ticks} #{screen.width}"
          input :one
          input :two
        end
        if state.asking
          vertical do
            input :name
            button("ok") { state.asking = false }
          end
        end
      end
    end
  end

  def busy
    screen = start(BUSY).press(:home, :right)
    yield screen
    screen.press("X").state.one
  end

  test "the cursor stays across bindings, timers, posts and resizes" do
    assert_equal "aXbcd", busy { |screen| screen.press(:f1) }
    assert_equal "aXbcd", busy { |screen| screen.advance(3) }
    assert_equal "aXbcd", busy { |screen| screen.press(:f2).deliver }
    assert_equal "aXbcd", busy { |screen| screen.app.post { state.ticks += 1 } && screen.deliver }
    assert_equal "aXbcd", busy { |screen| screen.resize(30, 8) }
  end

  test "the cursor stays while another input has the focus" do
    assert_equal "aXbcd", busy { |screen| screen.press(:tab, "z", :shift_tab) }
  end

  test "the cursor stays while a layer covers the input" do
    screen = start(BUSY).press(:home, :right, :f3, "n", :tab, :enter)
    assert_false screen.state.asking
    assert_equal "aXbcd", screen.press("X").state.one
  end

  # With no usable focus the first build lacks `b`, which the second one has again.
  TWICE = Kudamono.app do
    state a: "", b: "hello", c: ""
    on(:f1) { focus(:missing) }
    on(:f2) { focus(:c) }
    view do
      input :a
      input :b if focused?(:a) || focused?(:b)
      input :c
    end
  end

  test "an input missing only from the first of two builds keeps its cursor" do
    assert_equal "Xhello", start(TWICE).press(:tab, :home, :f1, :tab, "X").state.b
  end

  test "a focus dependent input that leaves the view starts afresh" do
    assert_equal "helloX", start(TWICE).press(:tab, :home, :f2, :shift_tab, :tab, "X").state.b
  end

  test "the user's own edits leave the cursor where the edit ends" do
    edits = {
      ["Z"] => "one tZ!wo",
      [Kudamono::Keys::Paste.new("YZ")] => "one tYZ!wo",
      [:backspace] => "one !wo",
      [:delete] => "one t!o",
      [:ctrl_u] => "!wo",
      [:ctrl_w] => "one !wo"
    }
    app = Kudamono.app do
      state text: "one two"
      view { input :text }
    end
    edits.each do |keys, expected|
      assert_equal expected, start(app).press(:left, :left, *keys, "!").state.text, keys.inspect
    end
  end

  MASKED = Kudamono.app do
    state secret: "pass", open: true
    on(:f1) { state.open = !state.open }
    on(:f2) { state.secret = "word" }
    view { input :secret, mask: true if state.open }
  end

  test "a masked input has the cursor at the end when it comes back or is reassigned" do
    assert_equal "pass!", start(MASKED).press(:home, :f1, :f1, "!").state.secret
    assert_equal "word!", start(MASKED).press(:home, :f2, "!").state.secret
  end

  WIDE = ["世界", "a👨\u200D👩\u200D👧", "ae\u0301"].freeze

  test "wide characters and long clusters keep the cursor or move it to the end" do
    WIDE.each do |text|
      app = Kudamono.app do
        state draft: text, open: true
        on(:f1) { state.open = !state.open }
        on(:f2) { state.draft = text.reverse }
        on(:f3) {}
        view { input :draft if state.open }
      end
      first, *rest = text.grapheme_clusters
      assert_equal "#{first}!#{rest.join}", start(app).press(:home, :right, :f3, "!").state.draft, text
      assert_equal "#{text}!", start(app).press(:home, :f1, :f1, "!").state.draft, text
      assert_equal "#{text.reverse}!", start(app).press(:home, :f2, "!").state.draft, text
    end
  end

  test "a symbol block given to input calls that method of the app on enter" do
    screen = start do
      state typed: "", sent: nil
      def send_it = state.sent = state.typed
      view { input :typed, &:send_it }
    end
    screen.type("hi")
    assert_equal "hi", screen.press(:enter).state.sent
  end

  test "an input hidden with width 0 does not take the focus, and gets it back when shown" do
    screen = start do
      state a: "", b: "", hidden: true
      on(:f1) { state.hidden = !state.hidden }
      view do
        input :a, width: (0 if state.hidden)
        input :b unless state.a == "x"
      end
    end
    screen.type("z")
    assert_equal ["", "z"], [screen.state.a, screen.state.b]
  end

  test "options that would replace the framework's own are unknown" do
    %i[state memory on_enter].each do |name|
      error = assert_raise(ArgumentError) do
        start do
          state a: ""
          view { input :a, name => 1 }
        end
      end
      assert_equal "unknown option :#{name}", error.message
    end
  end

end

class BoundInputTest < AppTestCase
  Todo = Struct.new(:title)

  test "in: edits a field of another object" do
    todo = Todo.new("milk")
    hash = { "title" => "a" }
    names = %w[x y]
    start do
      view do
        input :title, in: todo
        input "title", in: hash
        input 1, in: names
      end
    end.press("!", :tab, "b", :tab, "z")
    assert_equal "milk!", todo.title
    assert_equal({ "title" => "ab" }, hash)
    assert_equal %w[x yz], names
  end

  test "a missing hash key reads as empty and is written by typing" do
    hash = {}
    ui = start(width: 10, height: 1) { view { input :note, in: hash, placeholder: "new" } }
    assert_equal "new", ui.to_s.rstrip
    ui.press("a")
    assert_equal({ note: "a" }, hash)
  end

  test "in: nil and what has no such field raise when the view is built" do
    [nil, Data.define(:title).new("a"), Object.new].each do |target|
      error = assert_raise(ArgumentError) do
        start { state title: ""; view { input :title, in: target } }
      end
      assert_include error.message, "title="
    end
  end

  test "the object never gets the string the widget keeps" do
    hash = { title: "a" }
    ui = start(width: 10, height: 1) { view { input :title, in: hash } }
    ui.press("b")
    hash[:title] << "c"
    ui.press("d")
    assert_equal "abcd", hash[:title]
  end

  test "submits the value with a block" do
    sent = []
    hash = { title: "a" }
    start { view { input(:title, in: hash) { |value| sent << value } } }.press(:enter)
    assert_equal ["a"], sent
  end

  test "name: is what focus and focused? call an input" do
    ui = start(width: 20, height: 3) do
      state a: "", b: ""
      on(:f1) { focus(:second) }
      view do
        input :a
        input :b, name: "second"
        label "second" if focused?(:second)
      end
    end
    ui.press(:f1, "x")
    assert_equal "x", ui.state.b
    assert_include ui.to_s, "second"
  end

  test "a bound input can be named too, and keeps focus when the object is replaced" do
    app = Kudamono.app do
      state todo: { title: "" }, other: ""
      on(:f1) { state.todo = state.todo.dup }
      view do
        input :other
        input :title, in: state.todo, name: :title
      end
    end
    assert_equal "ab", start(app).press(:tab, "a", :f1, "b").state.todo[:title]
  end

  test "name: false means no name, so two inputs stay apart" do
    app = Kudamono.app do
      state a: "", b: "", todo: { c: "", d: "" }
      view do
        input :a, name: false
        input :b, name: false
        input :c, in: state.todo, name: false
        input :d, in: state.todo, name: false
      end
    end
    ui = start(app).press("1", :tab, "2", :tab, "3", :tab, "4")
    assert_equal %w[1 2], [ui.state.a, ui.state.b]
    assert_equal({ c: "3", d: "4" }, ui.state.todo)
  end

  # A form for whichever item is selected, under a name of its own.
  def detail_form(first, second)
    app = Kudamono.app do
      state items: [{ t: first }, { t: second }], selected: 0
      on(:f1) { state.selected = 1 - state.selected }
      on(:f2) { state.items = state.items.reverse }
      view { input :t, in: state.items[state.selected], name: :t }
    end
    start(app)
  end

  def texts(ui) = ui.state.items.map { |item| item[:t] }

  test "undo history does not carry over to another object under the same name" do
    ui = detail_form("abc", "").press(:ctrl_u, :f1, :ctrl_underscore)
    assert_equal ["", ""], texts(ui)
    ui = detail_form("abc", "abc").press(:end, "d", :backspace, :f1, :ctrl_underscore)
    assert_equal %w[abc abc], texts(ui)
  end

  test "a selection does not carry over to another object under the same name" do
    ui = detail_form("abc", "abc").press(:end, :shift_home, :f1, "x")
    assert_equal %w[abc xabc], texts(ui)
  end

  test "an object that stays keeps its history, also when the list is sorted" do
    app = Kudamono.app do
      state items: [{ t: "b" }, { t: "a" }]
      on(:f1) { state.items = state.items.sort_by { |item| item[:t] } }
      view do
        item = state.items.find { |one| one.key?(:edited) } || state.items.first
        item[:edited] = true
        input :t, in: item, name: :t
      end
    end
    ui = start(app).press("c", :f1, :ctrl_underscore)
    assert_equal %w[a b], texts(ui)
  end

  test "undo history does not carry over to another state under the same name" do
    app = Kudamono.app do
      state tab: :a, a: "abc", b: ""
      on(:f1) { state.tab = :b }
      view { input state.tab, name: :field }
    end
    ui = start(app).press(:ctrl_u, :f1, :ctrl_underscore)
    assert_equal ["", ""], [ui.state.a, ui.state.b]
  end

  test "two inputs that share a name do not wipe each other's history" do
    app = Kudamono.app do
      state a: "", b: ""
      # The same text in both, so that only what they edit tells them apart.
      on(change: :a) { |text| state.b = text }
      view do
        input :a, name: :same
        input :b, name: :same
      end
    end
    assert_equal "", start(app).press("x", :ctrl_underscore).state.a
  end

  # One input for each todo, in a counted list.
  LIST = Kudamono.app do
    state todos: [Todo.new("one"), Todo.new("two"), Todo.new("six")], seen: nil
    on(:f1) { state.todos = state.todos.reverse }
    on(:f2) { state.todos = state.todos.drop(1) }
    on(change: :todos) { |todos| state.seen = todos.map(&:title) }
    view do
      vertical(count: state.todos.size) { |i| input :title, in: state.todos[i] }
    end
  end

  def titles(ui) = ui.state.todos.map(&:title)

  test "focus and cursor follow the record when the list is reordered" do
    ui = start(LIST).press(:tab, :home, :right, :f1, "X")
    assert_equal ["six", "tXwo", "one"], titles(ui)
  end

  test "focus is settled when the record goes away" do
    ui = start(LIST).press(:f2, "!")
    assert_equal ["two!", "six"], titles(ui)
  end

  test "on(change:) sees edits made in an object of the state" do
    assert_equal ["one!", "two", "six"], start(LIST).press("!").state.seen
  end

  test "an editable table in a grid, over an array of hashes" do
    ui = start(width: 30, height: 4) do
      state rows: [{ name: "a", qty: "1" }, { name: "b", qty: "2" }]
      on(:f1) { state.rows = state.rows.reverse }
      view do
        grid columns: 2 do
          state.rows.each do |row|
            input :name, in: row
            input :qty, in: row
          end
        end
      end
    end
    ui.press(:tab, "0", :tab, "c", :f1, "d")
    assert_equal [{ name: "bcd", qty: "2" }, { name: "a", qty: "10" }], ui.state.rows
  end
end

class InputUndoTest < AppTestCase
  APP = Kudamono.app do
    state text: "", log: []
    on(:ctrl_underscore, :ctrl_y) { |key| state.log << key }
    on(:f1) { state.text = "app" }
    view { input(:text) { |value| state.log << value } }
  end

  def typed(text, *keys)
    ui = start(APP)
    ui.type(text)
    ui.press(*keys)
  end

  # The text after each of `times` undos.
  def undos(ui, times) = Array.new(times) { ui.press(:ctrl_underscore).state.text.dup }

  test "undoes typing a word at a time, and redoes it" do
    ui = typed("one  two three")
    assert_equal ["one  two ", "one  ", ""], undos(ui, 3)
    assert_equal "one  ", ui.press(:ctrl_y).state.text
    assert_equal "one  two three", ui.press(:ctrl_y, :ctrl_y).state.text
  end

  test "puts the cursor back too" do
    assert_equal "a|bc", typed("abc", :left, :left, "x", :ctrl_underscore, "|").state.text
    assert_equal "ax|bc", typed("abc", :left, :left, "x", :ctrl_underscore, :ctrl_y, "|").state.text
  end

  test "the keys are only taken when there is something to undo or redo" do
    ui = typed("", :ctrl_underscore, :ctrl_y)
    assert_equal %i[ctrl_underscore ctrl_y], ui.state.log
    ui.press("a", :ctrl_underscore, :ctrl_underscore, :ctrl_y, :ctrl_y)
    assert_equal %i[ctrl_underscore ctrl_y] * 2, ui.state.log
  end

  test "a cursor move, even there and back, starts a step" do
    assert_equal ["ab"], undos(typed("ab", :left, :right, "cd"), 1)
    assert_equal ["ab"], undos(typed("ab", :home, :end, "cd"), 1)
  end

  test "a run of backspaces or of deletes is one step" do
    assert_equal ["abcd"], undos(typed("abcd", :backspace, :backspace), 1)
    assert_equal ["abcd"], undos(typed("abcd", :home, :delete, :delete), 1)
    assert_equal ["ad", "abcd"], undos(typed("abcd", :left, :backspace, :backspace, :delete), 2)
  end

  test "a paste and each other edit is a step of its own" do
    ui = typed("ab")
    ui.paste("cd")
    ui.paste("ef")
    ui.type("gh")
    ui.press(:left, :ctrl_u, :end, :ctrl_w)
    assert_equal ["h", "abcdefgh", "abcdef", "abcd", "ab", ""], undos(ui, 6)
  end

  test "a new edit drops what could be redone" do
    ui = typed("ab cd", :ctrl_underscore, "x", :ctrl_y)
    assert_equal "ab x", ui.state.text
    assert_equal [:ctrl_y], ui.state.log
  end

  test "submitting does not count, and a key that changes nothing is no step" do
    assert_equal [""], undos(typed("ab", :delete, :enter), 1)
  end

  test "history goes when the app changes the text" do
    ui = typed("ab", :f1, :ctrl_underscore)
    assert_equal "app", ui.state.text
    assert_equal [:ctrl_underscore], ui.state.log
  end

  test "history goes with the input" do
    app = Kudamono.app do
      state text: "", open: true
      on(:f1) { state.open = !state.open }
      view { input :text if state.open }
    end
    assert_equal "ab", start(app).press("a", "b", :f1, :f1, :ctrl_underscore).state.text
  end

  test "undoing in a multiline input, a line break being a step" do
    app = Kudamono.app do
      state text: ""
      view { input :text, multiline: true }
    end
    ui = start(app).press("a", :enter, "b")
    assert_equal ["a\n", "a", ""], undos(ui, 3)
  end
end

class InputSelectionKeysTest < AppTestCase
  APP = Kudamono.app do
    state text: "", log: []
    on(:ctrl_x, :shift_left, :shift_up) { |key| state.log << key }
    on(:f1) { state.text = "app text" }
    view { input(:text) { |value| state.log << value } }
  end

  def typed(text, *keys)
    ui = start(APP)
    ui.type(text)
    ui.press(*keys)
  end

  # What is left after typing over the selection the keys make.
  def replaced(*keys, from: "one two three") = typed(from, *keys, "|").state.text

  test "shift with a move selects from the cursor, and typing replaces that" do
    assert_equal "one two thr|", replaced(:shift_left, :shift_left)
    assert_equal "|e two three", replaced(:home, :shift_right, :shift_right)
    assert_equal "one |", replaced(:left, :left, :left, :left, :left, :left, :left, :left, :left, :shift_end)
    assert_equal "|", replaced(:shift_home)
    assert_equal "|ee", replaced(:left, :left, :shift_home)
  end

  test "ctrl or alt with shift selects by word" do
    %i[ctrl_shift_left alt_shift_left].each { |key| assert_equal "one two |", replaced(key), key.to_s }
    %i[ctrl_shift_right alt_shift_right].each do |key|
      assert_equal "| two three", replaced(:home, key), key.to_s
    end
  end

  test "moving back to where it started selects nothing" do
    assert_equal "ab|", replaced(:shift_left, :shift_right, from: "ab")
  end

  test "left and right go to the ends of the selection, and end it" do
    assert_equal "a|bcd", replaced(:left, :shift_left, :shift_left, :left, from: "abcd")
    assert_equal "abc|d", replaced(:left, :shift_left, :shift_left, :right, from: "abcd")
    assert_equal "a|bcd", replaced(:home, :right, :shift_right, :shift_right, :left, from: "abcd")
    assert_equal "abc|d", replaced(:home, :right, :shift_right, :shift_right, :right, from: "abcd")
  end

  test "any other move ends it and moves from the cursor" do
    assert_equal "abcd|", replaced(:shift_left, :end, from: "abcd")
    assert_equal "|one two", replaced(:shift_left, :ctrl_left, :ctrl_left, from: "one two")
  end

  test "the deleting keys delete just the selection" do
    %i[backspace delete ctrl_w alt_backspace ctrl_backspace ctrl_u].each do |key|
      assert_equal "a|d", replaced(:left, :shift_left, :shift_left, key, from: "abcd"), key.to_s
    end
  end

  test "a paste replaces the selection, and an empty one leaves it" do
    ui = typed("abcd", :shift_left, :shift_left)
    ui.paste("")
    assert_equal "abcd", ui.state.text
    ui.paste("XY")
    assert_equal "abXY", ui.state.text
  end

  test "undo brings back what a selection replaced, without the selection" do
    # The cursor is where it was: at the start of what had been selected leftwards.
    assert_equal "ab|cd", replaced(:shift_left, :shift_left, "x", "y", :ctrl_underscore, from: "abcd")
    assert_equal "abc|d", replaced(:shift_left, :backspace, :ctrl_underscore, from: "abcd")
  end

  test "enter submits the whole value and leaves the selection" do
    ui = typed("abcd", :shift_left, :enter, "x")
    assert_equal ["abcd"], ui.state.log
    assert_equal "abcx", ui.state.text
  end

  test "ctrl_c copies the selection and ends it, so that another one quits" do
    ui = typed("abcd", :shift_left, :shift_left, :ctrl_c)
    assert_equal "cd", ui.copied
    assert_true ui.running?
    assert_equal "abcd", ui.state.text
    assert_false ui.press(:ctrl_c).running?
  end

  test "ctrl_x cuts the selection, as a step to undo" do
    ui = typed("abcd", :shift_left, :shift_left, :ctrl_x)
    assert_equal ["cd", "ab"], [ui.copied, ui.state.text]
    assert_equal [], ui.state.log
    assert_equal "abcd", ui.press(:ctrl_underscore).state.text
  end

  test "without a selection ctrl_c and ctrl_x are not taken" do
    ui = typed("ab", :ctrl_x, :shift_left, :shift_right, :ctrl_x)
    assert_equal %i[ctrl_x ctrl_x], ui.state.log
    assert_nil ui.copied
    assert_false ui.press(:ctrl_c).running?
  end

  test "nothing is copied or cut out of a masked input" do
    app = Kudamono.app do
      state text: "secret", log: []
      on(:ctrl_x) { state.log << :x }
      view { input :text, mask: true }
    end
    ui = start(app).press(:shift_home, :ctrl_x)
    assert_equal [[:x], "secret", nil], [ui.state.log, ui.state.text, ui.copied]
    assert_false ui.press(:ctrl_c).running?
  end

  test "a shift key that can't move is taken, and keeps the selection" do
    assert_equal "|", replaced(:shift_home, :shift_left, from: "ab")
    assert_equal [], typed("ab", :home, :shift_left, :shift_home).state.log
  end

  test "an empty input leaves the selection keys to the app" do
    assert_equal [:shift_left], typed("", :shift_left).state.log
  end

  test "a single line input leaves shift_up to the app" do
    assert_equal [:shift_up], typed("ab", :shift_up).state.log
  end

  test "an app change of the text drops the selection" do
    assert_equal "app text|", replaced(:shift_home, :f1, from: "abcd")
  end
end

class InputSelectionDrawingTest < WidgetTestCase
  def setup
    @state = Kudamono::State.new(draft: "abcdef")
    @memory = {}
  end

  def input(focused: true, **options)
    W::Input.new(:draft, state: @state, memory: @memory, **options).tap { |node| node.focused = focused }
  end

  # A new widget for each key, as each event builds the view again.
  def press(*keys, **options) = keys.each { |key| input(**options).handle(key) }

  # Reversed cells in brackets; underlined as well, in braces.
  def shown(width = 8, **options)
    cells = paint(input(**options), width, 1).send(:rows)[0]
    marks = { [false, false] => "%s", [true, false] => "[%s]", [true, true] => "{%s}" }
    cells.chunk { |cell| [cell.style.reverse, cell.style.reverse && cell.style.underline] }
         .map { |mark, run| format(marks.fetch(mark), run.map(&:char).join) }.join.rstrip
  end

  test "shows the selection reversed, with the cursor underlined on top" do
    press(:left, :shift_left, :shift_left)
    assert_equal "abc{d}[e]f", shown
    press(:right, :shift_left, :shift_left, :shift_left, :left, :shift_right, :shift_right)
    assert_equal "ab[cd]{e}f", shown
  end

  test "shows it only while focused" do
    press(:shift_home)
    assert_equal "abcdef", shown(focused: false)
    assert_equal "{a}[bcdef]", shown
  end

  test "is visible against a reversed or an underlined style" do
    press(:shift_left, :shift_left)
    looks = lambda do |**style|
      [4, 5, 0].map { |x| paint(input(**style), 8, 1).style_at(x, 0) }.map { |look| [look.reverse, look.underline] }
    end
    assert_equal [[false, true], [false, false], [true, false]], looks.call(reverse: true)
    assert_equal [[true, false], [true, true], [false, true]], looks.call(underline: true)
  end

  test "follows scrolling, wide characters, masks and zero width glyphs" do
    @state.draft = "abcdefgh"
    press(:left, :left, :shift_right, :shift_right)
    assert_equal "f[gh]{ }", shown(4)
    press(:home, :shift_end)
    assert_equal "[fgh]{ }", shown(4)
    @state.draft = "世界a\u200Bb"
    press(:shift_home)
    assert_equal "{世}[界ab]", shown
    press(:end, :shift_left, :shift_left, :shift_left)
    assert_equal "世界{a}[b]", shown
    assert_equal "••{•}[••]", shown(mask: true)
  end

  test "drag moves the cursor to the cell and selects from where it was" do
    node = input
    paint(node, 8, 1)
    node.click(1, 0)
    node.drag(4, 0)
    assert_equal "a[bcd]{e}f", shown
    node.drag(2, 5)
    assert_equal "a[b]{c}def", shown
    node.drag(-3, -1)
    assert_equal "{a}bcdef", shown
  end
end

# The view of a scrolled input that was clicked.
class InputClickScrollTest < AppTestCase
  # Shows "efghij" and a click on "g", with the cursor on it.
  def clicked
    ui = start(width: 6, height: 1) { state text: "abcdefghij"; view { input :text } }
    ui.press(*[:left] * 6).click("g")
  end

  test "a key that the input does not use leaves the clicked view" do
    assert_equal "efghij", clicked.press(:f1).to_s
  end

  test "typing and moving inside the clicked view leave it" do
    ui = clicked
    assert_equal "efXghi", ui.type("X").to_s
    assert_equal "efXghi", ui.press(:left, :left).to_s
    assert_equal "efXghi", ui.press(:right, :right, :right).to_s
  end

  test "the clicked view moves to show a cursor that leaves it" do
    ui = clicked
    assert_equal "abcdef", ui.press(:home).to_s
    assert_equal "fghij", ui.press(:end).to_s
    ui = clicked
    ui.press(:left, :left, :left)
    assert ui.style_at("d").reverse
  end

  test "a clicked view does not stay past the end of a shortened text" do
    ui = clicked.press(:ctrl_u)
    assert_equal "ghij", ui.to_s
    ui = clicked
    ui.state.text = "xy"
    assert_equal "xy", ui.press(:f1).to_s
  end

  test "a clicked view does not leave room after a text deleted to its end" do
    ui = clicked.press(:delete, :delete, :delete, :delete)
    assert_equal "bcdef", ui.to_s
  end

  test "a click near the end of wide or masked text does not move the view" do
    [{}, { mask: true }].each do |options|
      ui = start(width: 6, height: 1) { state text: "abcdefg世"; view { input :text, **options } }
      ui.press(:left)
      shown = ui.to_s
      assert_equal shown, ui.click(1, 0).press(:f1).to_s, options.inspect
    end
  end

  test "a clicked view keeps the cursor in sight when the width changes" do
    ui = start(width: 6, height: 1) { state text: "abcdefghij"; view { input :text } }
    ui.press(:left).click("i").resize(3, 1)
    assert_equal "ghi", ui.to_s
    assert ui.style_at("i").reverse
  end
end

# The mouse, from a press to the drag after it, through a whole app.
class InputDragTest < AppTestCase
  test "hovered? knows an input by its name:" do
    ui = start do
      state text: "abc"
      view do
        input :text, name: :search
        label "over" if hovered?(:search)
      end
    end
    assert_not_include ui.to_s, "over"
    assert_include ui.hover("abc").to_s, "over"
  end

  # Drags and copies, then drags the same again and types over it.
  def select(ui, from, to)
    ui.drag(from, to).press(:ctrl_c)
    copied = ui.copied
    ui.drag(from, to).type("_")
    copied
  end

  test "drag selects in an input, which copies and is typed over" do
    ui = start { state text: "abcdef"; view { input :text } }
    assert_equal ["bcd", "a_ef"], [select(ui, "b", "e"), ui.state.text]
  end

  test "drag selects leftwards and beyond the input" do
    ui = start(width: 12) { state text: "abcdef"; view { input :text, width: 8 } }
    ui.drag("e", "b").press(:ctrl_c)
    assert_equal "bcd", ui.copied
    ui.drag("c", [50, 4]).press(:ctrl_c)
    assert_equal "cdef", ui.copied
    ui.drag("c", [-3, -1]).press(:ctrl_c)
    assert_equal "ab", ui.copied
  end

  test "an input without focus gets it by the press, and the drag selects there" do
    ui = start { state first: "", text: "abcdef"; view { input :first; input :text } }
    assert_equal ["bcd", "a_ef", ""], [select(ui, "b", "e"), ui.state.text, ui.state.first]
  end

  test "drag selects rows in a multiline input" do
    ui = start(width: 10, height: 4) do
      state text: "abc\ndef"
      view { label "-"; input :text, multiline: true }
    end
    assert_equal ["bc\nd", "a_ef"], [select(ui, "b", "e"), ui.state.text]
  end

  test "drag selects in an input bound with in:" do
    todo = { title: "abcdef" }
    ui = start { view { label "-"; input :title, in: todo } }
    assert_equal ["bcd", "a_ef"], [select(ui, "b", "e"), todo[:title]]
  end

  test "a drag in a scrolled input goes by what is shown" do
    ui = start(width: 6, height: 1) { state text: "abcdefghij"; view { input :text } }
    ui.press(*[:left] * 6)
    assert_equal "efghij", ui.to_s
    # The view holds still, or "j" would have gone once "g" was pressed.
    ui.drag("g", "j").press(:ctrl_c)
    assert_equal "ghi", ui.copied
    ui.drag("g", "e").press(:ctrl_c)
    assert_equal "ef", ui.copied
  end

  test "drag selects in a dialog of an overlay" do
    ui = start(width: 30, height: 7) do
      state under: "zzzzzzzzzzzzzzzzzzzz", text: "abcdef"
      view do
        overlay do
          input :under
          vertical(width: 10, height: 1) { input :text }
        end
      end
    end
    assert_equal ["bcd", "a_ef"], [select(ui, "b", "e"), ui.state.text]
  end

  test "a drag goes to the input before a layout around it that takes drags" do
    ui = start do
      state text: "abcdef", dragged: 0
      view { vertical(keys: { drag: ->(_) { state.dragged += 1 } }) { input :text } }
    end
    ui.drag("b", "e").press(:ctrl_c)
    assert_equal ["bcd", 0], [ui.copied, ui.state.dragged]
  end
end

class InputViewHoldTest < AppTestCase
  def field(text = "abcdefghijklmnop", **options)
    start(width: 8, height: 1) { state text: text; view { input :text, **options } }
  end

  test "the text stays put while the cursor moves left through it, then scrolls at the left edge" do
    ui = field
    assert_equal "jklmnop", ui.to_s.rstrip
    7.times { assert_equal "jklmnop", ui.press(:left).to_s.rstrip }
    assert ui.style_at("j").reverse
    assert_equal "ijklmnop", ui.press(:left).to_s
    assert ui.style_at("i").reverse
  end

  test "moving right again stays put until the right edge" do
    ui = field
    10.times { ui.press(:left) }
    assert_equal "ghijklmn", ui.to_s
    7.times { assert_equal "ghijklmn", ui.press(:right).to_s }
    assert_equal "hijklmno", ui.press(:right).to_s
  end

  test "keys that arrive between two draws still leave the cursor in sight" do
    ui = field
    ui.press(*[:left] * 12, *[:right] * 2)
    assert ui.to_s.include?("g")
    assert ui.style_at("g").reverse
  end

  test "a held view follows wide characters and a new width" do
    ui = field("ab世界中国cd")
    ui.press(:left, :left, :left)
    assert ui.style_at("国").reverse
    ui.resize(5, 1)
    assert ui.style_at("国").reverse
    ui.resize(20, 1)
    assert_equal "ab世界中国cd", ui.to_s.rstrip
  end

  test "losing focus shows the start, and the view is back with it" do
    ui = start(width: 8, height: 2) do
      state text: "abcdefghijklmnop"
      view do
        input :text
        button("go") { nil }
      end
    end
    ui.press(:left, :left, :tab)
    assert_equal "abcdefgh", ui.to_s.split("\n").first
    assert_equal "jklmnop", ui.press(:tab).to_s.split("\n").first.rstrip
  end
end

# Dragging past the ends of an input whose text is longer than it is.
class InputDragScrollTest < AppTestCase
  def editor(text = "abcdefghijklmnopqrst", width: 10)
    start(width: 20, height: 1) do
      state text: text
      view { horizontal { label "> "; input :text, width: width } }
    end.press(:home)
  end

  # What Ctrl+C takes after a drag from the first cell to each of the others in turn.
  def dragged(ui, from, *cells)
    ui.drag([from, 0], [cells.first, 0])
    cells.drop(1).each { |x| ui.send(:send_keys, [Kudamono::Keys::Mouse.new(:drag, x, 0)]) }
    ui.press(:ctrl_c).copied
  end

  test "a drag past the right edge goes on beyond what is shown, a glyph at a time" do
    assert_equal "cdefghij", dragged(editor, 4, 17)
    assert_equal "cdefghij", dragged(editor, 4, 12)
    assert_equal "cdefghijkl", dragged(editor, 4, 17, 17, 17)
    assert_equal "cdefghi", dragged(editor, 4, 11)
  end

  test "a drag past the left edge goes back beyond what is shown, a glyph at a time" do
    ui = editor.press(:end)
    # Shows "lmnopqrst", with "o" under x 5.
    assert_equal "klmn", dragged(ui, 5, 0)
    ui = editor.press(:end)
    assert_equal "ijklmn", dragged(ui, 5, 1, 1, 1)
    ui = editor.press(:end)
    assert_equal "lmn", dragged(ui, 5, 2)
  end
end

# Home and End with Shift and Ctrl or Alt.
class InputModifiedSelectTest < AppTestCase
  def editor = start { state text: "abcdef"; view { input :text } }.press(:left, :left, :left)

  test "ctrl or alt with shift_home and shift_end select to the ends" do
    %i[ctrl_shift_home alt_shift_home].each do |key|
      assert_equal "abc", editor.press(key, :ctrl_c).copied, key.to_s
    end
    %i[ctrl_shift_end alt_shift_end].each do |key|
      assert_equal "def", editor.press(key, :ctrl_c).copied, key.to_s
    end
  end
end

# Ctrl or Alt with Delete, which deletes the word after the cursor.
class InputDeleteWordTest < AppTestCase
  KEYS = %i[ctrl_delete alt_delete].freeze

  def editor(text = "one two  three", **options) = start { state text: text; view { input :text, **options } }.press(:home)

  test "ctrl_delete and alt_delete delete to the end of the next word, undone in one step" do
    KEYS.each do |key|
      ui = editor.press(:right, :right, :right, key)
      assert_equal "one  three", ui.state.text, key.to_s
      assert_equal "one two  three", ui.press(:ctrl_underscore).state.text, key.to_s
    end
  end

  test "they delete everything after the cursor of a masked input" do
    KEYS.each { |key| assert_equal "o", editor(mask: true).press(:right, key).state.text, key.to_s }
  end

  test "they delete a selection" do
    KEYS.each { |key| assert_equal "e two  three", editor.press(:shift_right, :shift_right, key).state.text, key.to_s }
  end

  test "they delete the word after the cursor of a multiline input" do
    KEYS.each do |key|
      ui = start { state text: "one\ntwo three"; view { input :text, multiline: true } }
      assert_equal " three", ui.press(:ctrl_home, :ctrl_right, key).state.text.delete_prefix("one"), key.to_s
    end
  end
end
