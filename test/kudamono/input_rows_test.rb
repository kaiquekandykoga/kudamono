# frozen_string_literal: true

require "test_helper"

class InputRowsTest < Test::Unit::TestCase
  def rows(text, width)
    Kudamono::Widgets::InputRows.new(Kudamono::Width.clusters(text).to_a, width)
  end

  def shown(text, width)
    glyphs = Kudamono::Width.clusters(text).to_a
    layout = rows(text, width)
    (0...layout.count).map { |row| glyphs[layout.drawn(row)].join }
  end

  test "line breaks are rows" do
    assert_equal ["ab", "", "c"], shown("ab\n\nc", 10)
    assert_equal [""], shown("", 10)
    assert_equal ["a", ""], shown("a\n", 10)
    assert_equal ["", "", ""], shown("\n\n", 10)
  end

  test "wraps after the last space that fits, keeping every space" do
    assert_equal ["one two ", "three"], shown("one two three", 9)
    assert_equal ["ab ", "cdef"], shown("ab cdef", 5)
    assert_equal ["abcde", " fg"], shown("abcde fg", 5)
    assert_equal ["a  ", "  b", ""], shown("a    b", 3)
  end

  test "wraps inside a word that has no space before it" do
    assert_equal ["abc", "def", "g"], shown("abcdefg", 3)
    assert_equal ["ab ", "cde", "fg"], shown("ab cdefg", 3)
  end

  test "a line that fills the width gets an empty row for the cursor" do
    assert_equal ["abc", ""], shown("abc", 3)
    assert_equal ["abc", "", "d"], shown("abc\nd", 3)
    assert_equal ["a", "b", ""], shown("ab", 1)
    assert_equal ["ab ", ""], shown("ab ", 3)
  end

  test "wide characters are not cut, and one that never fits has its own row" do
    assert_equal ["a", "世", "界", ""], shown("a世界", 2)
    assert_equal ["世", "界"], shown("世界", 3)
    assert_equal ["世", "界", ""], shown("世界", 2)
    assert_equal ["a", "世", "b", ""], shown("a世b", 1)
  end

  test "a zero width character after a full row starts the next one" do
    assert_equal ["abc", "\u200B"], shown("abc\u200B", 3)
  end

  test "wraps after a zero width space, as a label does" do
    assert_equal ["aaaa\u200B", "bbbb\u200B", "cccc"], shown("aaaa\u200Bbbbb\u200Bcccc", 6)
    # One that starts a row is no place to leave it empty.
    assert_equal ["abc", "\u200Bdef", "g"], shown("abc\u200Bdefg", 3)
  end

  test "the row and column of a cursor position" do
    layout = rows("abc def\n世x", 4)
    assert_equal ["abc ", "def", "世x"], shown("abc def\n世x", 4)
    assert_equal [0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2], (0..10).map { |at| layout.row_of(at) }
    assert_equal [0, 1, 2, 3, 0, 1, 2, 3, 0, 2, 3], (0..10).map { |at| layout.column(at) }
  end

  test "the position in a row nearest to a column, from the left" do
    layout = rows("abc def\n世x", 4)
    assert_equal [0, 3, 3], [0, 3, 9].map { |column| layout.position(0, column) }
    assert_equal [4, 6, 7], [0, 2, 9].map { |column| layout.position(1, column) }
    assert_equal [8, 8, 9, 10], [0, 1, 2, 9].map { |column| layout.position(2, column) }
  end

  test "wraps between Chinese and Japanese characters, as a label does" do
    assert_equal ["abc 日本語", "日本語日本", ""], shown("abc 日本語日本語日本", 10)
    assert_equal ["日本", "語。日", "本"], shown("日本語。日本", 6)
    assert_equal ["ab ", "「日"], shown("ab 「日", 5)
    assert_equal ["日 ", "（本"], shown("日 （本", 5)
    assert_equal ["abc", "日"], shown("abc日", 4)
    assert_equal ["한글 ", "한글"], shown("한글 한글", 8)
  end

  test "every row of Japanese leaves the cursor a cell" do
    assert_equal ["日本", ""], shown("日本", 4)
    assert_equal ["日本", "", "語"], shown("日本\n語", 4)
    assert_equal ["日。", "。。", ""], shown("日。。。", 4)
  end

  test "lays out a long text quickly" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ["a" * 100_000, "a " * 50_000, "\n" * 100_000, "a #{"b" * 100_000}", "日" * 20_000].each do |text|
      layout = rows(text, 80)
      1000.times { |n| layout.column(n * 100) }
    end
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
  end

  test "keeps a mark that can't start a row with what it follows" do
    assert_equal ["漢", "字‼", "漢字", ""], shown("漢字‼漢字", 4)
  end

  test "wraps between fullwidth punctuation and Latin words, as a label does" do
    assert_equal ["漢字。", "Ruby"], shown("漢字。Ruby", 6)
  end
end
