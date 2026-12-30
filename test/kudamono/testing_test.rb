# frozen_string_literal: true

require "app_helper"
require "timeout"

class TestingTest < AppTestCase
  Clock = Kudamono.app do
    state ticks: 0, fast: 0
    every(1) { state.ticks += 1 }
    every(0.1) { state.fast += 1 }
    on("q") { quit }
    view { label "ticks #{state.ticks}" }
  end

  test "advance fires timers as time passes" do
    screen = start(Clock)
    screen.advance(0.5)
    assert_equal [0, 5], [screen.state.ticks, screen.state.fast]
    screen.advance(0.5)
    screen.advance(2)
    assert_equal [3, 30], [screen.state.ticks, screen.state.fast]
    assert_equal "ticks 3", screen.to_s.rstrip
  end

  test "advance stops after quit" do
    screen = start(Clock)
    screen.press("q")
    screen.advance(5)
    assert_equal 0, screen.state.ticks
  end

  test "resize redraws at the new size" do
    screen = start(width: 10, height: 1) { view { label "aaaa bbbb" } }
    screen.resize(4, 2)
    assert_equal "aaaa\nbbbb", screen.to_s
  end

  test "type goes through the key parser" do
    screen = start do
      state keys: []
      on { |key| state.keys << key }
      view { label "" }
    end
    screen.type("é \n\t")
    assert_equal ["é", " ", :enter, :tab], screen.state.keys
  end

  test "resize runs the view again with the new screen size" do
    ui = start(width: 10, height: 1) { view { label "#{screen.width}x#{screen.height}" } }
    ui.resize(20, 3)
    assert_equal "20x3", ui.to_s.rstrip
  end

  test "resizing to the same size does not run the view" do
    ui = start(width: 10, height: 1) do
      state runs: 0
      view { label state.runs += 1 }
    end
    ui.resize(10, 1)
    assert_equal 1, ui.state.runs
  end

  test "focus and an input's cursor survive a resize" do
    ui = start(width: 10, height: 2) do
      state a: "", b: ""
      view do
        input :a
        input :b
      end
    end
    ui.press(:tab, "x", "z", :left)
    ui.resize(20, 4)
    ui.press("y")
    assert_equal ["", "xyz"], [ui.state.a, ui.state.b]
  end

  test "redraw has no visible effect" do
    ui = start(width: 10, height: 1) do
      on(:ctrl_l) { redraw }
      view { label "x" }
    end
    ui.press(:ctrl_l)
    assert_equal "x", ui.to_s.rstrip
  end

  test "deliver runs a post on the app, then draws" do
    ui = start(width: 10, height: 1) do
      state seen: nil
      view { label state.seen.class }
    end
    app = ui.app
    app.post { state.seen = self }
    assert_same ui, ui.deliver
    assert_same app, ui.state.seen
    assert_not_equal "NilClass", ui.to_s.rstrip
  end

  test "deliver runs only the posts waiting when it starts, in order" do
    ui = start(width: 10, height: 1) do
      state seen: []
      def again
        state.seen << :again
        post { again } if state.seen.count(:again) < 3
      end
      view { label state.seen.size }
    end
    ui.app.post { ui.app.again }
    ui.app.post { state.seen << :second }
    ui.deliver
    assert_equal %i[again second], ui.state.seen
    ui.deliver
    assert_equal %i[again second again], ui.state.seen
  end

  test "quit in a post stops the app and the posts after it" do
    ui = start do
      state seen: []
      view { label "x" }
    end
    ui.app.post { quit }
    ui.app.post { state.seen << :after }
    ui.deliver
    assert_false ui.running?
    assert_equal [], ui.state.seen
    ui.deliver
    assert_equal [], ui.state.seen
  end

  test "press and advance leave posts waiting for deliver" do
    ui = start(Clock)
    ui.app.post { state.ticks = 100 }
    ui.press("z")
    ui.advance(1)
    assert_equal 1, ui.state.ticks
    ui.deliver
    assert_equal "ticks 100", ui.to_s.rstrip
  end

  test "paste goes through the parser as one edit, without end markers of its own" do
    ui = start(width: 30, height: 1) do
      state text: "", edits: []
      view do
        input :text
        state.edits << state.text unless state.edits.last == state.text
      end
    end
    assert_same ui, ui.paste("a\r\nb\e[20\e[201~1~c")
    assert_equal ["", "a bc"], ui.state.edits
    assert_equal "a bc", ui.to_s.rstrip
    ui.press("d")
    assert_equal "a bcd", ui.state.text
  end

  test "paste takes bytes that are not valid UTF-8" do
    ui = start do
      state text: ""
      view { input :text }
    end
    ui.paste("é\xFF")
    assert_equal "é\uFFFD", ui.state.text
  end

  test "type takes text in another encoding" do
    ui = start do
      state text: ""
      view { input :text }
    end
    ui.type("é".encode("ISO-8859-1"))
    assert_equal "é", ui.state.text
  end

  test "paste takes text in another encoding" do
    ui = start do
      state text: ""
      view { input :text }
    end
    ui.paste("é".encode("UTF-16LE"))
    assert_equal "é", ui.state.text
  end

  test "press takes a key as on does" do
    ui = start do
      state seen: []
      on(:q, "\n", 1, :space) { |key| state.seen << key }
      view { label "" }
    end
    ui.press(:q, "\n", 1, :space)
    assert_equal ["q", :enter, "1", " "], ui.state.seen
  end

  test "press passes a string of several characters on unchanged" do
    ui = start do
      state seen: []
      on { |key| state.seen << key }
      view { label "" }
    end
    assert_equal ["ab"], ui.press("ab").state.seen
  end

  test "deliver draws the view again though nothing was posted" do
    ui = start do
      state count: 0, a: "", b: ""
      view do
        label state.count
        input :a
        input :b
      end
    end
    ui.state.count = 5
    assert_equal "5", ui.deliver.to_s.lines.first.rstrip
    ui.app.focus(:b)
    ui.deliver.type("z")
    assert_equal ["", "z"], [ui.state.a, ui.state.b]
  end

  test "deliver builds nothing once the app has quit" do
    ui = start do
      state runs: 0
      on("q") { quit }
      view { label state.runs += 1 }
    end
    ui.press("q").deliver
    assert_equal 1, ui.state.runs
  end

  test "advance refuses to move the clock back" do
    ui = start(Clock)
    assert_raise(ArgumentError) { ui.advance(-1) }
    assert_equal 1, ui.advance(1).state.ticks
  end

  test "advance refuses what is no finite number of seconds" do
    ui = start(Clock)
    [Float::NAN, Float::INFINITY, "1", nil, Complex(1, 1)].each do |seconds|
      assert_raise(ArgumentError, seconds.inspect) { Timeout.timeout(2) { ui.advance(seconds) } }
    end
    assert_equal 1, ui.advance(0).advance(0.5).advance(Rational(1, 2)).state.ticks
  end

  test "type and paste take what is no string" do
    ui = start do
      state text: ""
      view { input :text }
    end
    assert_equal "2024abc", ui.type(2024).paste(:abc).state.text
  end


  # The keys an app sees when these are pressed.
  def pressed(*keys)
    ui = start do
      state seen: []
      on { |key| state.seen << key }
      view { label "" }
    end
    ui.press(*keys).state.seen
  end

  test "typing a joined emoji before another one keeps both whole" do
    ["👨‍👩‍👧", "🇧🇷"].each do |emoji|
      ui = start do
        state a: ""
        view { input :a }
      end
      ui.type(emoji).press(:left).type(emoji)
      assert_equal emoji * 2, ui.state.a
    end
  end

  test "press takes the name of a key as a string" do
    names = %w[enter esc f1 f12 ctrl_x ctrl_A alt_x alt_é alt_enter alt_ctrl_a ctrl_space page_up shift_tab]
    assert_equal %i[enter esc f1 f12 ctrl_x ctrl_a alt_x alt_é alt_enter alt_ctrl_a ctrl_space page_up shift_tab],
                 pressed(*names)
    assert_equal [" ", :tab], pressed("space", "ctrl_i")
    assert_equal ["paste", "shift_alt_up", "ctrl_1", "nope"], pressed("paste", "shift_alt_up", "ctrl_1", "nope")
  end

  test "press takes the names of modified keys" do
    names = %w[shift_up alt_up ctrl_shift_end alt_ctrl_shift_delete shift_enter ctrl_tab alt_shift_f3]
    assert_equal names.map(&:to_sym), pressed(*names)
    assert_equal %i[shift_f1 shift_f2 shift_f9 shift_f10 shift_f11], pressed(:shift_f1..:shift_f2, :shift_f9..:shift_f11)
  end

  test "press takes ranges, arrays and sets of keys" do
    assert_equal %w[a b c], pressed("a".."c")
    assert_equal %w[a b], pressed(%w[a b])
    assert_equal ["d", :enter], pressed(Set["d", "enter"])
    assert_equal %i[f9 f10 f11 f12], pressed(:f9..:f12)
    assert_equal %i[ctrl_g ctrl_k], pressed(:ctrl_g..:ctrl_k)
    assert_raise_message(/endless/) { pressed("a"..) }
  end

  test "press takes the name of alt with a character of several code points" do
    assert_equal [:alt_👍🏽], pressed("alt_👍🏽")
  end

  test "press composes a decomposed character" do
    assert_equal ["é"], pressed("e\u0301")
  end

  test "style_at gives the style of a cell or of the first place of a text" do
    screen = start(width: 12, height: 3) do
      view do
        label "ab Save", fg: :red
        label "日本 Go Save", bold: true
      end
    end
    assert_equal :red, screen.style_at(0, 0).fg
    assert_equal :red, screen.style_at("Save").fg
    assert_true screen.style_at("Go").bold
    assert_true screen.style_at("本").bold
    assert_true screen.style_at(1, 1).bold
    assert_equal Kudamono::Style.new, screen.style_at(0, 2)
  end

  test "style_at finds a text behind wide characters at its column" do
    screen = start(width: 10, height: 1) do
      view do
        horizontal do
          label "日本", width: 4
          label "x", fg: :red
        end
      end
    end
    assert_equal :red, screen.style_at("x").fg
    assert_equal :red, screen.style_at(4, 0).fg
    assert_nil screen.style_at(3, 0).fg
  end

  test "style_at refuses places outside of the screen and text that is not there" do
    screen = start(width: 4, height: 2) { view { label "ab cd" } }
    [[-1, 0], [4, 0], [0, 2], [0, -1], [0, nil], [0.5, 0]].each do |x, y|
      assert_raise(ArgumentError, "#{x}, #{y}") { screen.style_at(x, y) }
    end
    error = assert_raise(ArgumentError) { screen.style_at("ab cd") }
    assert_match "ab cd", error.message
  end

  test "an inline app takes only the rows its view needs, of at least 1 and at most the screen's" do
    app = Kudamono.app do
      state rows: 2
      on("+") { state.rows += 10 }
      on("0") { state.rows = 0 }
      view { state.rows.times { |i| label "row#{i} of #{screen.height}" } }
    end
    screen = Kudamono::Testing.start(app, width: 20, height: 5, inline: true)
    assert_equal "row0 of 5\nrow1 of 5", screen.to_s
    assert_equal 4, screen.press("+").to_s.count("\n")
    assert_equal "", screen.press("0").to_s
  end

  test "a growing widget of an inline app gets no more than it needs" do
    app = Kudamono.app do
      view do
        vertical(grow: 1, border: :single) { label "a" }
        label "b"
      end
    end
    screen = Kudamono::Testing.start(app, width: 5, height: 9, inline: true)
    assert_equal "┌───┐\n│a  │\n└───┘\nb", screen.to_s
  end

  test "what was copied can be read, as UTF-8 and unchanged by later changes to the string" do
    text = +"one"
    app = Kudamono.app do
      on("c") do
        copy text
        text << " changed"
      end
      on("n") { copy 2 }
      view { label "x" }
    end
    screen = Kudamono::Testing.start(app)
    assert_nil screen.copied
    assert_equal "one", screen.press("c").copied
    assert_equal "2", screen.press("n").copied
    assert_equal "2", screen.press("z").copied
  end

  test "click and scroll take a place as style_at does, and return the screen" do
    ui = start(width: 10, height: 2) { view { label "ab" } }
    assert_same ui, ui.click("ab").click(9, 1).scroll("ab", :up).scroll(0, 0, :down)
  end

  test "click and scroll refuse a place off the screen and another direction" do
    ui = start(width: 10, height: 2) { view { label "ab" } }
    assert_raise(ArgumentError) { ui.click(10, 0) }
    assert_raise(ArgumentError) { ui.click(0, -1) }
    assert_raise(ArgumentError) { ui.click(1) }
    assert_raise(ArgumentError) { ui.click("cd") }
    assert_raise(ArgumentError) { ui.scroll(0, 2, :up) }
    assert_raise(ArgumentError) { ui.scroll("ab", :sideways) }
    assert_raise(ArgumentError) { ui.scroll("ab") }
    assert_raise(ArgumentError) { ui.scroll(0, 0) }
  end

  test "click, scroll and style_at take a text in another encoding" do
    ui = start(width: 10, height: 1) { view { label "é", bold: true } }
    ["é".encode("ISO-8859-1"), "é".b, "é".encode("UTF-16LE")].each do |text|
      assert_true ui.style_at(text).bold, text.encoding.name
      assert_same ui, ui.click(text).scroll(text, :up)
    end
    error = assert_raise(ArgumentError) { ui.click("ü".b) }
    assert_match "is not on the screen", error.message
  end

  test "click and scroll do nothing after quit" do
    ui = start(width: 10, height: 2) do
      state got: []
      on("q") { quit }
      on(:up) { state.got << :up }
      view { button("Go") { state.got << :go } }
    end
    ui.press("q")
    ui.click("Go").scroll("Go", :up)
    assert_equal [], ui.state.got
  end
end

class TestingSaidTest < AppTestCase
  def builder(&extra)
    app = Kudamono.app do
      state n: 0, name: "typed"
      on("s") { say "n is #{state.n += 1}" }
      on("q") do
        say "bye"
        quit
      end
      view { label "n=#{state.n}" }
    end
    app.class_eval(&extra) if extra
    app
  end

  def inline(app = builder, width: 12) = Kudamono::Testing.start(app, width: width, height: 3, inline: true)

  test "said is all that has been said, in order, with the state of then" do
    ui = inline
    assert_equal "", ui.said
    ui.press("s", "s")
    assert_equal "n is 1\nn is 2", ui.said
    assert_equal "n=2", ui.to_s
  end

  test "it takes what label takes, and is drawn at the width and natural height" do
    ui = inline(width: 6)
    ui.app.say "one two three four", align: :right, fg: :green
    ui.app.say ""
    ui.app.say "x\ny"
    assert_equal "   one\n   two\n three\n  four\n\nx\ny", ui.deliver.said
  end

  test "with a block it takes view words" do
    app = builder do
      on("b") do
        say do
          horizontal(gap: 1) { label "v"; label "file" }
          input :name
          button("Go", name: :go) { nil }
        end
      end
      on("m", &:summary)
      define_method(:summary) { say { vertical(count: 5) { |i| label "row #{i}" } } }
    end
    ui = inline(app)
    ui.press("b")
    assert_equal "v file\ntyped\n[    Go    ]", ui.said
    assert_equal (0..4).map { |i| "row #{i}" }.join("\n"), inline(app).press("m").said
  end

  test "what is said leaves the view's inputs, focus and lists alone" do
    app = builder do
      on(:ctrl_t) { say { input :name; vertical(name: :list, scroll_to: 0) { label "l" } } }
      view do
        input :name
        button("B") { nil }
      end
    end
    ui = inline(app, width: 20)
    ui.press(:home, :ctrl_t, "X")
    assert_equal "Xtyped", ui.state.name
    assert_true ui.app.focused?(:name)
    ui.press(:tab, :ctrl_t, :tab)
    assert_true ui.app.focused?(:name)
  end

  test "a text or a block, not both and not neither" do
    app = inline.app
    assert_raise(ArgumentError) { app.say }
    assert_raise(ArgumentError) { app.say("a") { label "b" } }
    assert_raise(ArgumentError) { app.say(fg: :red) }
    assert_raise(ArgumentError) { app.say(fg: :red) { label "b" } }
  end

  test "it can't be used inside view" do
    app = builder { view { say "x" } }
    assert_raise_message("say can't be used inside view") { inline(app) }
  end

  test "what is said before quit counts, and nothing after it" do
    ui = inline
    ui.press("q")
    ui.app.say "late"
    assert_equal "bye", ui.deliver.said
  end

  test "said before the run is queued until it" do
    app = builder do
      define_method(:initialize) do
        super()
        say "early"
      end
    end
    assert_equal "early", inline(app).said
    assert_raise_message("say needs an inline app: run(inline: true)") { start(app) }
  end

  test "an app that isn't inline has nothing above it" do
    ui = start(builder)
    assert_raise_message("say needs an inline app: run(inline: true)") { ui.press("s") }
  end

  test "say uses the DSL's label, whatever the app calls its own" do
    app = builder do
      define_method(:label) { |content, **options| Kudamono::DSL.instance_method(:label).bind_call(self, "my #{content}", **options) }
    end
    ui = inline(app)
    ui.app.say "x"
    assert_equal "x", ui.deliver.said
  end

  test "type and paste take text that Ruby can't convert to be UTF-8" do
    screen = start do
      state keys: []
      on { |key| state.keys << key }
      view { label "" }
    end
    screen.type("a\u00e9".dup.force_encoding("UTF-7"))
    assert_equal ["a", "\u00e9"], screen.state.keys
  end

  test "paste takes text that Ruby can't convert to be UTF-8" do
    screen = start do
      state draft: ""
      view { input :draft }
    end
    screen.paste("b\u00e9".dup.force_encoding("UTF-7"))
    assert_equal "b\u00e9", screen.state.draft
  end

  test "a text on the screen is found whatever usable or unusable encoding names it" do
    screen = start { view { label "caf\u00e9", bold: true } }
    ["US-ASCII", "BINARY", "UTF-7"].each do |encoding|
      text = "caf\u00e9".dup.force_encoding(encoding)
      assert screen.style_at(text).bold, encoding
      assert_nothing_raised { screen.click(text).hover(text) }
    end
  end
end
