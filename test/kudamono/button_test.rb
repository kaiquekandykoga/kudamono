# frozen_string_literal: true

require "app_helper"
require "widget_helper"

class ButtonTest < WidgetTestCase
  def button(text = "Save", **options) = W::Button.new(text, key: :save, on_press: -> {}, **options)

  def row(width, text = "Save") = lines(button(text), width, 1).first

  test "draws the label between brackets" do
    assert_equal "[ Save ]", row(8)
    assert_equal 8, button.natural_width(20)
    assert_equal 1, button.natural_height(20)
    assert_equal "[ 42 ]", row(6, 42)
    assert_equal "[ a b ]", row(7, "a\e\nb")
  end

  test "keeps the brackets at the edges of a wider button, the label centred" do
    assert_equal "[   Save   ]", row(12)
    assert_equal "[  Save   ]", row(11)
  end

  test "truncates the label when too narrow" do
    assert_equal "[ Sa ]", row(6)
    assert_equal "[  ]", row(4)
    assert_equal "[   ]", row(5, "世界")
    (0..4).each { |width| assert_nothing_raised { paint(button, width, 1) } }
  end

  test "reverses its first row while focused" do
    node = button(fg: :red)
    assert_include paint(node, 8, 1).diff(nil), "\e[0;31m[ Save ]"
    node.focused = true
    assert_include paint(node, 8, 2).diff(nil), "\e[0;7;31m[ Save ]"
    assert_not_include paint(node, 8, 2).diff(nil), "\e[0;7;31m      "
  end

  test "background fills the whole area" do
    assert_include paint(button(bg: :blue), 8, 2).diff(nil), "\e[0;44m[ Save ]\e[2;1H        "
  end

  test "needs a block" do
    error = assert_raise(ArgumentError) { W::Button.new("x", key: :x) }
    assert_match(/block/, error.message)
  end

  test "a reversed button is un-reversed while focused" do
    node = button(reverse: true)
    assert_include paint(node, 8, 1).diff(nil), "\e[0;7m[ Save ]"
    node.focused = true
    assert_include paint(node, 8, 1).diff(nil), "\e[0m[ Save ]"
  end

  test "underlines its first row only, not the space painted below" do
    node = button(underline: true, bg: :red, height: 2)
    painted = paint(node, 8, 2).diff(nil)
    assert_include painted, "\e[0;4;41m[ Save ]"
    assert_include painted, "\e[0;41m        "
  end

end

class ButtonAppTest < AppTestCase
  test "enter and space run the block on the app, other keys pass through" do
    screen = start do
      state pressed: 0, keys: []
      def press! = state.pressed += 1
      on { |key| state.keys << key }
      view { button("Go") { press! } }
    end
    screen.press(:enter, " ", "x", :up)
    assert_equal 2, screen.state.pressed
    assert_equal ["x", :up], screen.state.keys
  end

  test "a button without a block raises" do
    error = assert_raise(ArgumentError) { start { view { button("x") } } }
    assert_match(/block/, error.message)
  end

  test "a named button can be focused and asked about" do
    screen = start do
      state got: nil
      on("a") { focus :save }
      on("b") { focus "other" }
      view do
        button("Other", name: "other") { state.got = :other }
        button("Save", name: :save) { state.got = :save }
        label "#{focused?("save")} #{focused?(:other)}"
      end
    end
    screen.press("a")
    assert_include screen.to_s, "true false"
    screen.press(:enter)
    assert_equal :save, screen.state.got
    screen.press("b", :enter)
    assert_equal :other, screen.state.got
  end

  test "a button keeps focus when its label changes" do
    screen = start do
      state n: 0
      view do
        button("first") { nil }
        button("n=#{state.n}") { state.n += 1 }
      end
    end
    screen.press(:tab, :enter, :enter)
    assert_equal 2, screen.state.n
  end

  test "equal buttons made in a loop are distinct" do
    screen = start do
      state got: []
      view { 3.times { |i| button("x") { state.got << i } } }
    end
    screen.press(:enter, :tab, :enter, :tab, :enter, :tab, :enter, :shift_tab, :enter)
    assert_equal [0, 1, 2, 0, 2], screen.state.got
  end

  test "a button appearing earlier does not move the focus" do
    screen = start do
      state extra: false, got: []
      on(:f1) { state.extra = true }
      view do
        button("new") { state.got << :new } if state.extra
        button("a") { state.got << :a }
        button("b") { state.got << :b }
      end
    end
    screen.press(:tab, :f1, :enter)
    assert_equal [:b], screen.state.got
  end

  test "when the focused one of a loop is removed, its successor takes the focus" do
    screen = start do
      state items: %w[a b c], removed: []
      view do
        state.items.each do |item|
          button(item) { state.removed << state.items.delete(item) }
        end
      end
    end
    screen.press(:tab, :enter, :enter)
    assert_equal %w[b c], screen.state.removed
  end

  test "identity holds when the view is built twice to settle focus" do
    screen = start do
      state open: true, got: []
      on(:f1) { state.open = false }
      view do
        input :draft if state.open
        2.times { |i| button("x") { state.got << i } }
      end
      state draft: ""
    end
    screen.press(:f1, :enter, :tab, :enter)
    assert_equal [0, 1], screen.state.got
  end

  test "buttons and inputs share the tab order, and names never clash with buttons" do
    screen = start do
      state a: "", b: "", pressed: 0
      view do
        input :a
        button("go") { state.pressed += 1 }
        input :b
        label "#{focused?(:a)} #{focused?(:b)}"
      end
    end
    screen.press("1", :tab)
    assert_include screen.to_s, "false false"
    screen.press(:enter, :tab, "2", :tab, "3")
    assert_equal ["13", "2", 1], [screen.state.a, screen.state.b, screen.state.pressed]
  end

  test "symbol blocks call methods of the app, and such buttons stay distinct" do
    screen = start do
      state got: []
      def one = state.got << 1
      def two = state.got << 2
      view do
        button("one", &:one)
        button("two", &:two)
      end
    end
    screen.press(:enter, :tab, :enter, :tab, " ")
    assert_equal [1, 2, 1], screen.state.got
  end

  test "buttons sharing a symbol block are told apart by the line that calls button" do
    screen = start do
      state first: true, got: []
      on(:f1) { state.first = false }
      def one = state.got << 1
      def two = state.got << 2
      view do
        button("One", &:one) if state.first
        button("Two", &:two)
        button("Three", &:one)
      end
    end
    screen.press(:tab, :f1, :enter)
    assert_equal [2], screen.state.got
  end

  test "a button's name can be anything with to_s" do
    screen = start do
      state got: []
      on("a") { focus 2 }
      view do
        [1, 2].each { |item| button(item, name: item) { state.got << item } }
        label "#{focused?(1)} #{focused?(2)}"
      end
    end
    screen.press("a", :enter)
    assert_equal [2], screen.state.got
    assert_include screen.to_s, "false true"
    assert_true screen.app.focused?("2")
  end

  test "a button hidden with a size of 0 does not take the focus" do
    [{ width: 0 }, { height: 0 }].each do |hidden|
      screen = start do
        state pressed: []
        view do
          button("a", **hidden) { state.pressed << :a }
          button("b") { state.pressed << :b }
          button("c") { state.pressed << :c }
        end
      end
      screen.press(:enter, :tab, :tab, :enter)
      assert_equal %i[b b], screen.state.pressed, hidden.inspect
    end
  end

  test "nothing inside a hidden layout takes the focus" do
    screen = start do
      state pressed: []
      view do
        horizontal(height: 0) { button("a") { state.pressed << :a } }
        overlay(width: 0) { button("b") { state.pressed << :b } }
        grid(columns: 1, height: 0) { button("c") { state.pressed << :c } }
        button("d") { state.pressed << :d }
      end
    end
    screen.press(:enter, :tab, :enter)
    assert_equal %i[d d], screen.state.pressed
  end

  test "the focus comes back to a button that is shown again" do
    screen = start do
      state hidden: false, pressed: 0
      on(:f1) { state.hidden = !state.hidden }
      view { button("a", height: (0 if state.hidden)) { state.pressed += 1 } }
    end
    screen.press(:f1, :enter)
    assert_equal 0, screen.state.pressed
    assert_equal 1, screen.press(:f1, :enter).state.pressed
  end


  test "options that would replace the framework's own are unknown" do
    %i[key on_press].each do |name|
      error = assert_raise(ArgumentError) { start { view { button("x", name => 1) {} } } }
      assert_equal "unknown option :#{name}", error.message
    end
  end

end
