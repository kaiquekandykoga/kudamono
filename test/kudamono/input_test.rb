# frozen_string_literal: true

require "widget_helper"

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

  test "ctrl_u deletes everything before the cursor" do
    press("a", "b", "c", :left, :ctrl_u)
    assert_equal "c", @state.draft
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

  test "ctrl_w works the same when masked" do
    @state.draft = "one two"
    input(mask: true).handle(:ctrl_w)
    assert_equal "one ", @state.draft
    assert_equal "••••[ ]", shown(mask: true)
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

  test "cursor starts at the end and is clamped after outside changes" do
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
    assert_equal "ab c d ", @state.draft
    assert_equal [], @sent
  end
end
