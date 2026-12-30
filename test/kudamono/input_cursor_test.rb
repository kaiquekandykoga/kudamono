# frozen_string_literal: true

require "test_helper"

# Where the terminal's own cursor belongs, and what is under it.
class InputTerminalCursorTest < Test::Unit::TestCase
  PLAIN = Kudamono::Style.new
  DIM = Kudamono::Style.new(dim: true)
  REVERSE = Kudamono::Style.new(reverse: true)

  def start(width: 20, height: 5, &block)
    @runtime = Kudamono::Runtime.new(Kudamono.app(&block).new, mouse: true)
    @runtime.resize(width, height)
  end

  def press(*keys) = keys.each { |key| @runtime.press(key) }

  # The column, row and bare style; nil without a cursor.
  def cursor
    spot = @runtime.canvas.cursor
    spot && [spot.x, spot.y, spot.style]
  end

  def field(value = "", width: 20, **options)
    start(width: width) do
      state name: value
      view { input :name, **options }
    end
  end

  test "it is where the next character goes, and on the one there" do
    field("ab")
    assert_equal [2, 0, PLAIN], cursor
    press(:left)
    assert_equal [1, 0, PLAIN], cursor
  end

  test "under it the text keeps the input's own look" do
    field("ab", underline: true)
    press(:home)
    assert_equal [0, 0, Kudamono::Style.new(underline: true)], cursor
  end

  test "a placeholder and a suggestion stay dim under it" do
    field(placeholder: "name")
    assert_equal [0, 0, DIM], cursor
    field("ab", suggest: "abc")
    assert_equal [2, 0, DIM], cursor
  end

  test "a selected cell keeps the selection's look under it" do
    field("abc")
    press(:shift_left)
    assert_equal [2, 0, REVERSE], cursor
    press(:home, :shift_right)
    assert_equal [1, 0, PLAIN], cursor
  end

  test "a mask and wide characters take their columns" do
    field("ab", mask: true)
    assert_equal [2, 0, PLAIN], cursor
    field("あい")
    assert_equal [4, 0, PLAIN], cursor
    press(:left)
    assert_equal [2, 0, PLAIN], cursor
  end

  test "at the right edge it stays inside the input" do
    field("abcdefgh", width: 5)
    assert_equal [4, 0, PLAIN], cursor
    field("あいうえ", width: 5)
    assert_equal [4, 0, PLAIN], cursor
  end

  test "in several lines it is on the cursor's row" do
    start do
      state text: "ab\ncd"
      view { input :text, multiline: true, height: 3 }
    end
    assert_equal [2, 1, PLAIN], cursor
    press(:up)
    assert_equal [2, 0, PLAIN], cursor
    press(:shift_down)
    assert_equal [2, 1, PLAIN], cursor
    press(:shift_up)
    assert_equal [2, 0, PLAIN], cursor
    press(:home, :end, :shift_down)
    assert_equal [2, 1, PLAIN], cursor
    press(:up, :end, :shift_right, :shift_left)
    assert_equal [2, 0, PLAIN], cursor
  end

  test "several empty lines have it on the dim placeholder" do
    start do
      state text: ""
      view { input :text, multiline: true, height: 3, placeholder: "one\ntwo" }
    end
    assert_equal [0, 0, DIM], cursor
  end

  test "there is none without a focused input" do
    start { view { button("ok") {} } }
    assert_nil cursor
    start { view { label "a" } }
    assert_nil cursor
    start do
      state name: ""
      view do
        input :name
        button("ok") {}
      end
    end
    press(:tab)
    assert_nil cursor
  end

  test "what is drawn over the input hides it" do
    start do
      state name: "ab", toast: false
      on(:ctrl_t) { state.toast = true }
      view do
        overlay do
          vertical { input :name }
          label "covered", width: 20 if state.toast
        end
      end
    end
    assert_not_nil cursor
    press(:ctrl_t)
    assert_nil cursor
  end

  test "an input scrolled out of sight has none, and one partly in sight does if its row is" do
    start(height: 3) do
      state text: "a\nb\nc"
      view do
        vertical(name: :list, scroll: true) do
          input :text, multiline: true, height: 3
          6.times { |i| label "r#{i}" }
        end
      end
    end
    press(:tab)
    assert_equal [1, 2, PLAIN], cursor
    # Partly out of sight, with the cursor's row still in it.
    press(:page_down)
    assert_equal [1, 0, PLAIN], cursor
    press(:page_down)
    assert_nil cursor
  end
end
