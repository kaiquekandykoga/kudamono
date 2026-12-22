# frozen_string_literal: true

require "test_helper"

class WidthTest < Test::Unit::TestCase
  W = Kudamono::Width

  test "ascii and latin take one column each" do
    assert_equal 5, W.of("hello")
    assert_equal 4, W.of("café")
    assert_equal 0, W.of("")
  end

  test "east asian wide and emoji take two" do
    assert_equal 4, W.of("世界")
    assert_equal 2, W.of("한")
    assert_equal 2, W.of("Ａ")
    assert_equal 2, W.of("🍎")
  end

  test "combining and zero width characters take none" do
    assert_equal 1, W.of("e\u0301")
    assert_equal 0, W.of("\u200B")
  end

  test "VS16, ZWJ sequences, flags and skin tones take two" do
    assert_equal 1, W.of("\u2764")
    assert_equal 2, W.of("\u2764\uFE0F")
    assert_equal 2, W.of("👨\u200D👩\u200D👧")
    assert_equal 2, W.of("🇧🇷")
    assert_equal 2, W.of("👍🏽")
  end

  test "clean turns tabs into spaces and drops control characters" do
    assert_equal "a b", W.clean("a\tb")
    assert_equal "[31mred", W.clean("\e[31mred\a\r\x7F\u009B")
    assert_equal "a\nb", W.clean("a\nb")
  end

  test "clean scrubs invalid bytes" do
    assert_equal "a\uFFFDb", W.clean("a\xFFb")
    assert_equal "é", W.clean("é".b)
    assert_equal "42", W.clean(42)
  end

  test "truncate never splits a wide character" do
    assert_equal "hel", W.truncate("hello", 3)
    assert_equal "a", W.truncate("a世", 2)
    assert_equal "", W.truncate("abc", 0)
    assert_equal "", W.truncate("abc", -1)
  end

  test "wrap breaks on words" do
    assert_equal ["hello big", "world"], W.wrap("hello big world", 9)
  end

  test "wrap honours newlines and keeps blank lines" do
    assert_equal ["a", "", "b", ""], W.wrap("a\n\nb\n", 5)
    assert_equal [""], W.wrap("", 5)
    assert_equal ["  in"], W.wrap("  in", 5)
  end

  test "wrap breaks words that are too long" do
    assert_equal ["ab", "cdefg", "hij k"], W.wrap("ab cdefghij k", 5)
  end

  test "wrap terminates on impossible widths" do
    assert_equal ["a", "b"], W.wrap("a世b", 1)
    assert_equal [""], W.wrap("世", 1)
    assert_equal [], W.wrap("abc", 0)
  end

  test "truncate with no room gives nothing" do
    assert_equal "", W.truncate("世界", 0)
    assert_equal "", W.truncate("世界", -3)
    assert_equal "", W.truncate("abc", -10)
  end

  test "clean handles control characters in ascii text" do
    assert_equal "a b", W.clean("a\tb")
    assert_equal "ab", W.clean("a\rb")
    assert_equal "a[0m", W.clean("a\e[0m")
    assert_equal "ab", W.clean("a\x7Fb")
  end

  test "clean converts other encodings to UTF-8" do
    accented = ["é".encode(Encoding::ISO_8859_1), "é".encode(Encoding::UTF_16LE), "é".b]
    ascii = [Encoding::ISO_8859_1, Encoding::UTF_16LE, Encoding::BINARY, Encoding::US_ASCII]
            .map { |encoding| "abc".encode(encoding) }
    { "é" => accented, "abc" => ascii }.each do |expected, texts|
      texts.each do |text|
        assert_equal expected, W.clean(text)
        assert_equal Encoding::UTF_8, W.clean(text).encoding
      end
    end
  end

  test "clean leaves frozen strings untouched" do
    plain = "plain\ntext"
    dirty = "a\tb\e"
    assert_equal "plain\ntext", W.clean(plain)
    assert_not_same plain, W.clean(plain)
    assert_equal "a b", W.clean(dirty)
    assert_equal "a\tb\e", dirty
  end

  test "combining and joined sequences are measured and cut as one cluster" do
    family = "👨\u200D👩\u200D👧"
    assert_equal 4, W.of("e\u0301a#{family}")
    assert_equal "e\u0301", W.truncate("e\u0301a", 1)
    assert_equal "a", W.truncate("a#{family}", 2)
    assert_equal "a#{family}", W.truncate("a#{family}b", 3)
    assert_equal "ç", W.truncate("ç\u00ADã", 1).delete("\u00AD")
  end

  test "measures and cuts narrow text outside ascii" do
    assert_equal 6, W.of("ação─→")
    assert_equal "сло", W.truncate("слово", 3)
    assert_equal "ação", W.truncate("ação", 9)
    assert_equal "", W.truncate("ação", -1)
  end

  test "of treats other encodings and invalid bytes as it always has" do
    assert_equal 2, W.of("é!".encode(Encoding::ISO_8859_1))
    assert_equal 3, W.of("é!".b)
    assert_equal 2, W.of("a\xFF")
    assert_raise(Encoding::CompatibilityError) { W.of("é!".encode(Encoding::UTF_16LE)) }
  end

  test "more distinct clusters than the cache holds are all measured right" do
    2.times do
      (0x4E00...0x6300).each { |code| assert_equal 2, W.of_cluster(code.chr(Encoding::UTF_8)) }
      (0x400...0x430).each { |code| assert_equal 1, W.of_cluster(code.chr(Encoding::UTF_8)) }
    end
  end

  test "every narrow character is one cluster and one column" do
    accepted = (0..0x3FFFF).reject { |code| code.between?(0xD800, 0xDFFF) }
                           .map { |code| code.chr(Encoding::UTF_8) }.grep(W::NARROW)
    assert_operator accepted.size, :>, 2000
    accepted.delete("\n")
    wrong = accepted.reject do |char|
      W.of_cluster(char) == 1 && "a#{char}#{char}a".each_grapheme_cluster.count == 4
    end
    assert_equal [], wrong
    assert_equal accepted.size, accepted.join.each_grapheme_cluster.count
    assert_equal accepted.size, accepted.reverse.join.each_grapheme_cluster.count
  end

  test "narrow text excludes what joins, combines, hides or takes two columns" do
    ["e\u0301", "\u200D", "\u00AD", "\u200B", "\u0483", "\u2028", "\u25FD", "世", "🍎", "\u231A"].each do |text|
      assert_false W.narrow?(text), text.dump
    end
    assert_true W.narrow?("ação слово αβγ │─┼· →≤\n")
  end
end
