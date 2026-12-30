# frozen_string_literal: true

require "widget_helper"

# Selecting the word or line at a cell, as a double click does.
class InputSelectWordTest < WidgetTestCase
  def setup
    @state = Kudamono::State.new(draft: "")
    @memory = {}
    @copied = []
  end

  # An input drawn as it would be before a click.
  def drawn(text, width: 20, height: 1, type: W::Input, **options)
    @state.draft = text
    node = type.new(:draft, state: @state, memory: @memory, copy: ->(taken) { @copied << taken }, **options)
    node.focused = true
    paint(node, width, height)
    node
  end

  # What gets copied from the selection made.
  def selection_of(node)
    node.handle(:ctrl_c) ? @copied.pop : nil
  end

  def word(text, x, y = 0, **options)
    node = drawn(text, **options)
    assert_true node.select_word(x, y)
    selection_of(node)
  end

  def line(text, x, y = 0, **options)
    node = drawn(text, **options)
    assert_true node.select_line(x, y)
    selection_of(node)
  end

  test "selects the run of spaces or of other text under the cell" do
    assert_equal "two", word("one two  three", 5)
    assert_equal "one", word("one two  three", 0)
    assert_equal "  ", word("one two  three", 8)
    assert_equal "a-b.c", word("a-b.c d", 2)
  end

  test "leaves the cursor at its end" do
    node = drawn("one two three")
    node.select_word(5, 0)
    node.handle(:right)
    node.handle("|")
    assert_equal "one two| three", @state.draft
  end

  test "past the end of the text takes the last run, and empty text nothing" do
    assert_equal "two", word("one two", 15)
    assert_equal "  ", word("one  ", 15)
    assert_nil word("", 3)
  end

  test "a wide glyph is one cell of its word" do
    assert_equal "\u6F22\u5B57", word("\u6F22\u5B57 x", 3)
  end

  test "a masked text is one word" do
    node = drawn("ab cd", mask: true)
    node.select_word(1, 0)
    node.handle("z")
    assert_equal "z", @state.draft
  end

  test "select_line takes the whole text of a single line" do
    assert_equal "one two", line("one two", 1)
    assert_nil line("", 0)
  end

  test "dragging on extends from the start of the word" do
    node = drawn("one two three")
    node.select_word(5, 0)
    node.drag(11, 0)
    assert_equal "two thr", selection_of(node)
  end

  test "in a multiline input a word or line stops at the line breaks" do
    options = { type: W::MultilineInput, height: 4 }
    text = "one two\n\n  three\nfour"
    assert_equal "two", word(text, 5, 0, **options)
    assert_equal "two", word(text, 18, 0, **options)
    assert_nil word(text, 3, 1, **options)
    assert_equal "  ", word(text, 1, 2, **options)
    assert_equal "four", word(text, 10, 3, **options)
    assert_equal "  three", line(text, 3, 2, **options)
    assert_equal "one two", line(text, 19, 0, **options)
    assert_nil line(text, 0, 1, **options)
    assert_equal "four", line(text, 0, 3, **options)
  end

  test "a text ending in a line break has an empty last line to select nothing on" do
    assert_nil word("ab\n", 0, 1, type: W::MultilineInput, height: 2)
  end

  test "a wrapped line is one line" do
    assert_equal "one two three", line("one two three", 1, 1, type: W::MultilineInput, width: 9, height: 3)
  end

  test "other widgets have nothing to select" do
    node = label("text")
    assert_false node.select_word(0, 0)
    assert_false node.select_line(0, 0)
  end
end
