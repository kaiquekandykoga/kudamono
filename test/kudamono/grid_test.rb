# frozen_string_literal: true

require "widget_helper"

class GridTest < WidgetTestCase
  def grid(*texts, **options) = tree(W::Grid.new(**options), *texts.map { |text| cell(text) })

  def cell(text) = text.is_a?(String) ? label(text, wrap: false) : text

  test "children fill equal cells left to right, then top to bottom" do
    assert_equal ["a  b", "c"], lines(grid("a", "b", "c", columns: 2), 6, 2)
    assert_equal ["a    b", "", "c", ""], lines(grid("a", "b", "c", columns: 2, rows: 2), 10, 4)
  end

  test "equal tracks share every cell of the space" do
    assert_equal ["aaabbbcccc"], lines(grid("a" * 9, "b" * 9, "c" * 9, columns: 3), 10, 1)
  end

  test "tracks are fixed, automatic or growing" do
    node = grid("abcdef", "gh", "ijklmnop", "q", "rstu", "v", columns: [3, :auto, :grow])
    assert_equal ["abcgh  ijklm", "q  rstuv"], lines(node, 12, 2)
  end

  test "fixed and growing rows, with further rows as tall as their content" do
    node = grid("a", "b", "c\nd", columns: 1, rows: [2, :grow])
    assert_equal ["a", "", "b", "", "c", "d"], lines(node, 1, 6)
  end

  test "listed rows exist without children" do
    node = grid("a", columns: 1, rows: [:auto, 2, 1], row_gap: 1)
    assert_equal 6, node.natural_height(5)
  end

  test "gap sets both directions, and either can be overridden" do
    assert_equal ["a b", "", "c d"], lines(grid("a", "b", "c", "d", columns: [:auto, :auto], gap: 1), 5, 3)
    node = grid("a", "b", "c", "d", columns: [:auto, :auto], gap: 1, column_gap: 3, row_gap: 0)
    assert_equal ["a   b", "c   d", ""], lines(node, 5, 3)
  end

  test "a child's own size counts for automatic tracks and stays inside its cell" do
    node = grid(label("x", width: 3, height: 2, bg: :red), "y", "z", columns: [:auto, :auto])
    assert_equal ["x  y", "", "z"], lines(node, 8, 3)
    squeezed = grid(label("abcdef", width: 6, wrap: false), "z", columns: [3, :auto])
    assert_equal ["abcz"], lines(squeezed, 4, 1)
    narrow = paint(grid(label("", width: 1, height: 1, bg: :red), columns: 1, rows: [2]), 3, 2).diff(nil)
    assert_include narrow, "\e[0;41m \e[0m  "
  end

  test "grow on a child means nothing in a grid" do
    assert_equal ["a  b"], lines(grid(label("a", grow: 5), "b", columns: 2), 6, 1)
  end

  test "automatic rows are measured with the real column widths" do
    node = grid(label("aa bb"), label("c"), label("d"), columns: [2, :auto])
    assert_equal ["aac", "bb", "d"], lines(node, 3, 3)
    assert_equal 3, node.natural_height(3)
  end

  test "bad tracks raise and name the value" do
    [0, -2, [], "2", nil, :grow, 1.5].each do |bad|
      error = assert_raise(ArgumentError) { W::Grid.new(columns: bad) }
      assert_include error.message, bad.inspect
    end
    [0, :wide, -1, 2.0, "3"].each do |bad|
      error = assert_raise(ArgumentError) { W::Grid.new(columns: [1, bad]) }
      assert_include error.message, bad.inspect
      error = assert_raise(ArgumentError) { W::Grid.new(columns: 1, rows: [bad]) }
      assert_include error.message, bad.inspect
    end
    assert_nothing_raised { W::Grid.new(columns: 1, rows: []) }
    assert_raise(ArgumentError) { W::Grid.new }
  end

  test "natural size makes every growing track as large as the largest" do
    node = grid("a", "bbbb", "cc", "d\ne\nf", columns: [:grow, :grow], gap: 1, padding: 1)
    assert_equal 11, node.natural_width(40)
    assert_equal 7, node.natural_height(11)
    mixed = grid("aaa", "b", columns: [5, :auto, :grow], border: :single)
    assert_equal 8, mixed.natural_width(40)
    bordered = grid("a", "bbbb", columns: 2, border: :single)
    assert_equal ["┌─────────┐", "│a   bbbb │", "└─────────┘"], lines(bordered, 11, 3)
  end

  test "a grid laid out at its natural size cuts nothing off" do
    node = grid("ab", "cdefg", "h", columns: [:grow, :grow, :auto], column_gap: 1)
    width = node.natural_width(40)
    assert_equal ["ab    cdefg h"], lines(node, width, node.natural_height(width))
  end

  test "a title widens the natural size" do
    assert_equal 9, grid("a", columns: 1, title: "title").natural_width(40)
  end

  test "overflow is clipped and tiny sizes never crash" do
    node = grid("世界", "abc", "d", columns: [:auto, 4, :grow], rows: [3], gap: 2, border: :round, title: "t", padding: 1)
    [[0, 0], [1, 1], [1, 0], [0, 1], [2, 2], [3, 9], [9, 3]].each do |width, height|
      assert_nothing_raised { paint(node, width, height) }
      assert_nothing_raised { node.natural_height(width) + node.natural_width(width) }
    end
    assert_nothing_raised { paint(W::Grid.new(columns: 2), 4, 4) }
    assert_equal 0, W::Grid.new(columns: 2).natural_height(4)
    assert_equal ["abc"], lines(grid("abcd", "e", columns: [:auto, :auto]), 3, 1)
  end

  test "columns are limited to the room left, so cells wrap" do
    node = grid("key", label("one two three four"), columns: [:auto, :auto], column_gap: 1)
    assert_equal ["key one two", "    three", "    four"], lines(node, 12, 3)
    assert_equal 3, node.natural_height(12)
  end

  test "rows are limited to the room left, so a vertical inside scrolls" do
    inner = tree(W::Vertical.new(scroll_to: 9), *(0..9).map { |i| label("i#{i}") })
    assert_equal %w[i8 i9], lines(tree(W::Grid.new(columns: 1), inner), 2, 2)
  end

  test "nil column_gap and row_gap mean the gap" do
    node = grid("a", "b", "c", "d", columns: [:auto, :auto], gap: 1, column_gap: nil, row_gap: nil)
    assert_equal ["a b", "", "c d"], lines(node, 5, 3)
    assert_equal ["ab"], lines(grid("a", "b", columns: [:auto, :auto], gap: nil), 2, 1)
  end

  test "fractional column and row gaps are rounded down" do
    node = grid("a", "b", "c", "d", "e", "f", columns: [:auto, :auto], column_gap: 1.5, row_gap: 1.5)
    assert_equal ["a b", "", "c d", "", "e f"], lines(node, 3, 5)
    assert_equal [3, 5], [node.natural_width(9), node.natural_height(3)]
  end

  test "rows: nil means no listed rows" do
    assert_equal %w[a b], lines(grid("a", "b", columns: 1, rows: nil), 1, 2)
  end

  test "rows: false means no listed rows, as nil does" do
    assert_equal %w[a b], lines(grid("a", "b", columns: 1, rows: false), 1, 2)
    assert_raise(ArgumentError) { W::Grid.new(columns: 1, rows: true) }
  end

  test "fixed columns are reserved before an auto one" do
    node = grid(label("a very long name here"), "42", columns: [:auto, 3])
    assert_equal ["a very 42", "long", "name", "here"], lines(node, 10, 4)
    assert_equal 4, node.natural_height(10)
  end

  test "fixed rows are reserved before an auto one" do
    node = grid("1\n2\n3\n4", "s", columns: 1, rows: [:auto, 1])
    assert_equal ["1", "2", "s"], lines(node, 1, 3)
  end

  test "an endless gap is not needed with a single child" do
    node = grid("a", columns: 1, gap: Float::INFINITY)
    assert_equal ["a"], lines(node, 3, 1)
    assert_equal [1, 1], [node.natural_width(3), node.natural_height(3)]
  end

  test "column and row gaps of a wrong type are refused at once" do
    %i[gap column_gap row_gap].each do |option|
      ["1", true].each do |value|
        error = assert_raise(ArgumentError) { W::Grid.new(columns: 1, option => value) }
        assert_equal "invalid #{option} #{value.inspect}", error.message
      end
    end
  end

  test "a cell without width does not count towards the height of its row" do
    boxed = tree(W::Vertical.new(border: :single), label("x"))
    squeezed = grid(label("aaaaaa"), boxed, columns: %i[auto auto])
    assert_equal 1, squeezed.natural_height(6)
    narrow = grid(label("ab"), label("x", width: 0, height: 4), columns: 2)
    assert_equal 1, narrow.natural_height(6)
  end

  test "a cell hidden with height 0 adds no width to its column" do
    node = grid(label("ok"), label("a hidden detail", height: 0), columns: 1)
    assert_equal 2, node.natural_width(40)
  end

  test "a column keeps a fixed width or a minimum of its cells when space is short" do
    %i[width min_width].each do |option|
      node = grid(label("x" * 30, wrap: false), label("yyy", option => 5), columns: %i[auto auto])
      assert_equal ["#{"x" * 15}yyy"], lines(node, 20, 1)
    end
  end

  test "a row keeps a fixed height or a minimum of its cells when space is short" do
    %i[height min_height].each do |option|
      node = grid(label("a\nb\nc\nd\ne"), label("ZZ", option => 1), columns: 1)
      assert_equal %w[a b c ZZ], lines(node, 2, 4)
    end
  end

  test "a track keeps the largest size of its shown cells, and no more than it has" do
    node = grid(label("x" * 30, wrap: false), label("a", width: 2), label("x", wrap: false), label("b", width: 4),
                label("hidden", width: 9, height: 0), columns: %i[auto auto])
    # The second column keeps the 4 of "b", and the first gets the other 16.
    assert_equal "x#{" " * 15}b", lines(node, 20, 3)[1]
  end

  test "kept sizes that can't all fit, and endless ones, take what there is" do
    both = grid(label("aaaaaa", width: 6), label("bbbbbb", width: 6), columns: %i[auto auto])
    assert_equal ["aaaaaabb"], lines(both, 8, 1)
    endless = grid(label("x" * 9, wrap: false), label("y", min_width: Float::INFINITY), columns: %i[auto auto])
    assert_nothing_raised { lines(endless, 8, 1) }
  end

  test "growing tracks keep nothing back, and share what is left" do
    node = grid(label("x" * 30, wrap: false), label("yyy", width: 5), columns: %i[auto grow])
    assert_equal ["x" * 20], lines(node, 20, 1)
  end

  test "an automatic row or column whose cells are all hidden takes no gap" do
    rows = grid(label("a"), label("b", height: 0), label("c"), columns: 1, gap: 1)
    listed = grid(label("a"), label("b", height: 0), label("c"), columns: [:auto], gap: 1)
    [rows, listed].each do |node|
      assert_equal ["a", "", "c"], lines(node, 3, 3)
      assert_equal 3, node.natural_height(3)
    end
    cells = [label("a"), label("x", width: 0), label("c")]
    columns = grid(*cells, columns: %i[auto auto auto], gap: 1)
    assert_equal ["a c"], lines(columns, 5, 1)
    assert_equal 3, columns.natural_width(9)
    assert_equal ["ac"], lines(grid(label("a"), label("x", width: 0), label("c"), columns: %i[auto auto auto]), 2, 1)
  end

  test "sized, growing and empty tracks keep their gaps" do
    hidden = -> { label("h", height: 0) }
    assert_equal ["a", "", "", "", "c"], lines(grid("a", hidden.(), "c", columns: 1, rows: [1, 1, 1], gap: 1), 1, 5)
    growing = grid("a", hidden.(), "c", columns: 1, rows: %i[auto grow auto], gap: 1)
    assert_equal ["a", "", "", "c"], lines(growing, 1, 4)
    assert_equal ["a c"], lines(grid("a", label("h", width: 0), "c", columns: [:auto, 1, :auto]), 3, 1)
    empty = grid("a", columns: %i[auto auto], column_gap: 3)
    assert_equal 4, empty.natural_width(9)
    assert_equal 3, grid("a", columns: 1, rows: %i[auto auto auto], row_gap: 1).natural_height(9)
  end

  test "an added row or column of hidden cells changes nothing" do
    random = Random.new(1)
    500.times do
      columns = Array.new(random.rand(1..3)) { [:auto, :grow, 3].sample(random: random) }
      texts = Array.new(random.rand(columns.size..9)) { ["a", "bb cc", "ddddddd", "e\nf"].sample(random: random) }
      rows = Array.new(texts.size.fdiv(columns.size).ceil) { [:auto, :auto, :grow, 2].sample(random: random) }
      gaps = { column_gap: random.rand(3), row_gap: random.rand(3) }
      plain = grid(*texts, columns: columns, rows: rows, **gaps)
      padded = random.rand(2).zero? ? with_row(random, texts, columns, rows, gaps) : with_column(random, texts, columns, rows, gaps)
      width, height = random.rand(0..24), random.rand(0..12)
      context = "#{texts} #{columns} #{rows} #{gaps} at #{width}x#{height}"
      assert_equal lines(plain, width, height), lines(padded, width, height), context
      assert_equal plain.natural_width(width), padded.natural_width(width), context
      assert_equal plain.natural_height(width), padded.natural_height(width), context
    end
  end

  def hidden_cell(random) = label("zzzzzzzzzzzz", **[{ height: 0 }, { width: 0 }, { max_height: 0 }].sample(random: random))

  # Only after a full row, so that no other cell moves.
  def with_row(random, texts, columns, rows, gaps)
    at = random.rand(0..(texts.size / columns.size))
    cells = texts.dup.insert(at * columns.size, *Array.new(columns.size) { hidden_cell(random) })
    grid(*cells, columns: columns, rows: rows.dup.insert(at, :auto), **gaps)
  end

  def with_column(random, texts, columns, rows, gaps)
    at = random.rand(0..columns.size)
    cells = texts.each_slice(columns.size).flat_map do |row|
      at <= row.size ? row.dup.insert(at, hidden_cell(random)) : row
    end
    grid(*cells, columns: columns.dup.insert(at, :auto), rows: rows, **gaps)
  end
end
