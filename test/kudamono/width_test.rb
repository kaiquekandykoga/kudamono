# frozen_string_literal: true

require "test_helper"

class WidthTest < Test::Unit::TestCase
  W = Kudamono::Width

  test "utf8 takes bytes without a usable encoding to be UTF-8" do
    ["BINARY", "US-ASCII", "UTF-7"].each do |encoding|
      text = "caf\u00e9".dup.force_encoding(encoding)
      assert_equal "caf\u00e9", W.utf8(text), encoding
      assert_equal Encoding.find(encoding), text.encoding, "the caller's string is left as it is"
    end
  end

  test "utf8 converts other encodings and replaces what is invalid" do
    assert_equal "caf\u00e9", W.utf8("caf\u00e9".encode("ISO-8859-1"))
    assert_equal "caf\u00e9", W.utf8("caf\u00e9".encode("UTF-16LE"))
    assert_equal "a\uFFFDb", W.utf8("a\xFFb")
    assert_equal "a\uFFFDb", W.utf8("a\xFFb".b)
    assert_predicate W.utf8("a\xFF".dup.force_encoding("UTF-7")), :valid_encoding?
  end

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
    assert_equal "red", W.clean("\e[31mred\a\r\x7F\u009B")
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
    assert_equal "a\nb", W.clean("a\rb")
    assert_equal "a", W.clean("a\e[0m")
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

  test "clean removes whole CSI sequences" do
    assert_equal "ok", W.clean("\e[32mok\e[0m")
    assert_equal "ab", W.clean("a\e[?25l\e[2;5H\e[38:5:1m\e[1 q\e[@\e[~b")
    assert_equal "é世", W.clean("\e[1;31mé\e[K世\e[m")
  end

  test "clean removes whole OSC sequences ended by BEL or ST" do
    assert_equal "ab", W.clean("a\e]0;title\ab")
    assert_equal "link", W.clean("\e]8;;https://example.com/é\e\\link\e]8;;\e\\")
  end

  test "clean removes whole sequences with intermediate bytes" do
    assert_equal "x", W.clean("\e(Bx")
    assert_equal "bold.", W.clean("\e[1mbold\e(B\e[m.")
    assert_equal "ab", W.clean("a\e#8\e $~b")
  end

  test "clean drops only the ESC of what is not a whole sequence" do
    assert_equal "a", W.clean("a\e")
    assert_equal "]b\nc", W.clean("\e]b\nc")
    assert_equal "]a\nb", W.clean("\e]a\nb\a")
    assert_equal "[1", W.clean("\e[1")
    assert_equal "[1\nm", W.clean("\e[1\nm")
    assert_equal "[ m", W.clean("\e[\tm")
    assert_equal "(", W.clean("\e(")
    assert_equal "(\nB", W.clean("\e(\nB")
    assert_equal "[32m", W.clean("[32m")
  end

  test "clean leaves no control character, whatever a removal joins together" do
    assert_equal "[31mx", W.clean("\e\e[0m[31mx")
    assert_equal "]0;t", W.clean("\e]0;t\e[0m\a")
  end

  test "truncate and wrap measure text without its escape sequences" do
    assert_equal "ok", W.truncate("\e[32mokay\e[0m", 2)
    assert_equal ["ok go"], W.wrap("\e[32mok\e[0m go", 5)
  end

  test "spaces dropped for not fitting still break the line" do
    assert_equal ["ab", "c"], W.wrap("ab  c", 3)
    assert_equal ["ab", "cde", "f"], W.wrap("ab  cde f", 3)
    assert_equal ["abc"], W.wrap("abc ", 3)
    assert_equal ["ab"], W.wrap("     ab", 4)
    assert_equal ["ab"], W.wrap("ab   ", 3)
  end

  test "clean removes whole DCS, SOS, PM and APC strings ended by ST" do
    assert_equal "abcde", W.clean("a\ePq#0;2\e\\b\e_Gf=1\e\\c\e^x\e\\d\eXz\e\\e")
    assert_equal "Pab", W.clean("\ePa\ab")
    assert_equal "Pab", W.clean("\ePab")
    assert_equal "_a\nb", W.clean("\e_a\nb\e\\")
  end

  test "clean removes whole two byte sequences" do
    assert_equal "abcdef", W.clean("\e7a\e8b\e=c\e>d\eMe\ecf")
    assert_equal "ab", W.clean("a\e0\eO\eQ\eW\eY\eZ\e\\\e`\e~b")
  end

  test "clean removes whole sequences in their 8-bit form" do
    assert_equal "red.x", W.clean("\u009B31mred\u009Dtitle\u009C.\u0090q\u009Cx")
    assert_equal "abcde", W.clean("a\u009D0;t\ab\u009D0;t\e\\c\u0098s\u009Cd\u009Ep\u009C\u009Fa\e\\e")
    assert_equal "ab", W.clean("a\e]0;t\u009C\ePq\u009Cb")
  end

  test "clean drops only the control character of an unfinished 8-bit sequence" do
    assert_equal "1\nm", W.clean("\u009B1\nm")
    assert_equal "a\nb", W.clean("\u009Da\nb\u009C")
    assert_equal "ab", W.clean("\u0090a\u009D\u009Cb")
    assert_equal "qx", W.clean("\u0090q\ax")
  end

  test "clean stays quick on unfinished 8-bit sequences" do
    ["\u009B", "\u009D", "\u0090", "\u0098", "\u009E", "\u009F", "\u009D\u0090", "\u009B1;"].each do |start|
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      W.clean(start * 50_000)
      assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2, start.dump
    end
  end

  test "a sequence passed through tmux goes whole" do
    assert_equal "abc", W.clean("\ePtmux;\e\e]8;;x\a\e\\abc")
    assert_equal "abc", W.clean("\ePtmux;\e\e]52;c;eA==\e\e\\\e\\abc")
    inner = "\ePtmux;\e\e]0;t\a\e\\"
    assert_equal "ab", W.clean("a\ePtmux;#{inner.gsub("\e", "\e\e")}\e\\b")
  end

  test "clean stays quick on unfinished tmux passthroughs" do
    ["\ePtmux;" * 50_000, "\ePtmux;#{"\e\e" * 50_000}", "\ePtmux;#{"a" * 100_000}",
     "\ePtmux;\e\e]8;;" * 20_000, "\ePtmux;#{"\e\ePtmux;" * 50_000}"].each do |text|
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      W.clean(text)
      assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2, text[0, 30].dump
    end
  end

  test "line and paragraph separators break lines" do
    assert_equal "one\ntwo\nthree", W.clean("one\u2028two\u2029three")
    assert_equal ["one", "two"], W.wrap("one\u2028two", 9)
  end

  test "trigrams, hexagrams and counting rods are wide" do
    [0x2630..0x2637, 0x268A..0x268F, 0x4DC0..0x4DFF, 0x1D300..0x1D356, 0x1D360..0x1D376].each do |range|
      range.each { |code| assert_equal 2, W.of(code.chr(Encoding::UTF_8)), code.to_s(16) }
    end
    ["\u262F", "\u2638", "\u2689", "\u2690", "\u{1D357}", "\u{1D377}"].each { |char| assert_equal 1, W.of(char) }
  end

  test "the later Tangut blocks are wide" do
    [0x18D00..0x18D1E, 0x18D80..0x18DF2].each do |range|
      range.each { |code| assert_equal 2, W.of(code.chr(Encoding::UTF_8)), code.to_s(16) }
    end
    ["\u{18D1F}", "\u{18D7F}", "\u{18DF3}"].each { |char| assert_equal 1, W.of(char) }
  end

  test "format characters that are drawn take a column, and the other ones none" do
    visible = [*0x0600..0x0605, 0x06DD, 0x070F, 0x0890, 0x0891, 0x08E2, 0x110BD, 0x110CD]
    visible.each { |code| assert_equal 1, W.of(code.chr(Encoding::UTF_8)), code.to_s(16) }
    ["\u061C", "\u00AD", "\u200B", "\u{110C2}"].each { |char| assert_equal 0, W.of(char), char.dump }
    canvas = Kudamono::Canvas.new(3, 1)
    canvas.write(0, 0, "a\u06DDb")
    assert_include canvas.to_s, "a\u06DDb"
  end

  test "US-ASCII with high bytes is read as UTF-8, as command output is under LANG=C" do
    text = "caf\xC3\xA9".dup.force_encoding(Encoding::US_ASCII)
    assert_equal "café", W.clean(text)
    assert_equal Encoding::US_ASCII, text.encoding
  end

  test "clean never raises, whatever the encoding" do
    Encoding.list.each do |encoding|
      text = "a\xC3\xA9\xFF\e[31m".dup.force_encoding(encoding)
      assert_nothing_raised(encoding.name) { assert_true W.clean(text).valid_encoding? }
    end
    assert_equal "é\uFFFD", W.clean("é\xFF".dup.force_encoding("UTF-7"))
  end

  test "vertical tabs, form feeds and next lines break lines" do
    assert_equal "a\nb\nc\nd", W.clean("a\vb\fc\u0085d")
  end

  test "overstruck text, as man prints to a pipe, is read once" do
    assert_equal "NAM x", W.clean("N\bNA\bAM\bM _\bx")
    assert_equal "x", W.clean("_\bx\bx")
    assert_equal "é世", W.clean("é\bé_\b世")
    ["a\b", "a\b ", "a \b"].each { |text| assert_equal text.delete("\b"), W.clean(text), text.dump }
    assert_equal "a\nb", W.clean("a\n\bb")
    assert_equal "ab", W.clean("a\e\bb")
    assert_equal "xy", W.clean("\e[1m\bx\e[m\by")
  end

  test "clean stays quick on backspaces" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ["a\b", "\b", "a", "\u009D\b"].each { |part| W.clean("#{part * 50_000}\b") }
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
  end

  test "the last line of a paragraph keeps the trailing spaces that fit" do
    assert_equal ["x   "], W.wrap("x   ", 5)
    assert_equal ["ab ", "  "], W.wrap("ab \n  ", 3)
    assert_equal ["ab", "cd "], W.wrap("ab cd ", 3)
  end

  test "wrap breaks at Unicode spaces, which are treated as spaces" do
    assert_equal ["ab", "cd"], W.wrap("ab\u2003cd", 4)
    assert_equal ["日本", "日本"], W.wrap("日本\u3000日本", 5)
    assert_equal ["a\u2003b"], W.wrap("a\u2003b", 3)
    assert_equal ["ab", "c"], W.wrap("ab\u2003\u2003c", 3)
    assert_equal ["ab"], W.wrap("\u2003\u2003\u2003ab", 2)
    ["\u1680", "\u2000", "\u2006", "\u2008", "\u200A", "\u205F"].each do |space|
      assert_equal ["ab", "cd"], W.wrap("ab#{space}cd", 3), space.dump
    end
  end

  test "wrap does not break at no-break spaces" do
    ["\u00A0", "\u2007", "\u202F"].each do |space|
      assert_equal ["a", "b#{space}c"], W.wrap("a b#{space}c", 3), space.dump
    end
  end

  test "wrap stays quick on long runs of spaces" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    W.wrap("#{" \u2003" * 50_000}a b", 200_000)
    W.wrap("a#{" " * 100_000}b c", 200_000)
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
  end

  test "a zero width space is a place to break" do
    assert_equal ["ab\u200b", "cd"], W.wrap("ab\u200bcd", 3)
    assert_equal ["ab\u200bcd"], W.wrap("ab\u200bcd", 4)
  end

  test "the later Hangul vowels and finals have no width" do
    (0xD7B0..0xD7FB).each { |code| assert_equal 0, W.of(code.chr(Encoding::UTF_8)), code.to_s(16) }
  end

  test "circled numbers on black squares, of ambiguous width, take one column" do
    (0x3248..0x324F).each { |code| assert_equal 1, W.of(code.chr(Encoding::UTF_8)), code.to_s(16) }
    assert_equal [2, 2], [W.of("\u3247"), W.of("\u3250")]
  end

  test "emoji newer than the Unicode tables of the oldest Ruby are wide" do
    [0x1F6D8, *0x1FA89..0x1FA8A, *0x1FA8E..0x1FA8F, 0x1FABE, 0x1FAC6, 0x1FAC8, 0x1FACD, 0x1FADC, 0x1FADF,
     *0x1FAE9..0x1FAEA, 0x1FAEF].each { |code| assert_equal 2, W.of(code.chr(Encoding::UTF_8)), code.to_s(16) }
  end

  test "wrap stays quick on long unspaced text and wide lines" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_equal ["日" * 4_000], W.wrap("日" * 4_000, 8_000)
    assert_equal 1, W.wrap("日\u200b" * 4_000, 8_000).size
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
  end

  test "a carriage return on its own starts a new line" do
    assert_equal "10%\n20%\n30%", W.clean("10%\r20%\r30%")
    assert_equal "a\nb", W.clean("a\r\r\e[0mb")
    assert_equal "é\n世", W.clean("é\e[31m\r\a世")
    assert_equal ["10%", "20%"], W.wrap("10%\r20%", 9)
  end

  test "a carriage return next to a line feed or an end of the text is dropped" do
    ["a\r\nb", "a\n\rb", "a\r\r\nb", "a\r\e[0m\nb", "a\n\a\r\x7Fb", "a\r\u2028b", "a\v\rb", "a\n\e[0m\rb"].each do |text|
      assert_equal "a\nb", W.clean(text), text.dump
    end
    ["\ra", "a\r", "\e[0m\ra", "a\r\e[0m", "\a\ra\r\u009B"].each { |text| assert_equal "a", W.clean(text), text.dump }
    assert_equal "", W.clean("\r\r")
  end

  test "a carriage return inside a sequence is part of it" do
    assert_equal "ab", W.clean("a\e]0;x\ry\ab")
    assert_equal "a\n[31mb", W.clean("a\e\r[31mb")
  end

  test "clean stays quick on carriage returns" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ["\r" * 100_000, "\r\e[m" * 50_000, "\r\e" * 50_000, "a\r" * 50_000, "é\a\r" * 50_000,
     "\r\e]" * 50_000].each { |text| W.clean(text) }
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
  end

  test "overstruck text with the underscore printed second keeps the character" do
    assert_equal "ab", W.clean("a\b_b\b_")
    assert_equal "a", W.clean("a\b_\b_")
    assert_equal "a", W.clean("_\ba")
    assert_equal "_", W.clean("_\b_")
    assert_equal "a", W.clean("a\b_\ba")
  end

  test "overstruck combining characters are read once" do
    assert_equal "e\u0301", W.clean("e\u0301\be\u0301")
    assert_equal "e\u0301x", W.clean("_\be\u0301\be\u0301x")
    assert_equal "e\u0301", W.clean("e\u0301\b_")
    assert_equal "be\u0301", W.clean("b\bbe\u0301\be\u0301")
  end

  test "overstruck wide characters take a backspace for each column" do
    ["漢\b\b漢", "_\b_\b漢", "__\b\b漢", "漢\b漢", "漢\b\b__", "__\b\b漢\b\b漢"].each do |text|
      assert_equal "漢", W.clean(text), text.dump
    end
    assert_equal "漢字", W.clean("漢\b\b漢字\b\b字")
    assert_equal "__a", W.clean("__\b\ba")
  end

  test "clean stays quick on overstruck marks and wide characters" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ["a#{"\u0301" * 100_000}\b", "\u0301" * 100_000 + "\b", "e\u0301\b" * 50_000, "漢\b\b" * 50_000,
     "__\b\b" * 50_000, "a\b_" * 50_000, "a#{"\b_" * 100_000}\b"].each { |text| W.clean(text) }
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
  end

  test "the newest combining marks take no column on any Ruby" do
    [0x0897, *0x1ACF..0x1ADD, *0x1AE0..0x1AEB, *0x10D69..0x10D6D, *0x10EFA..0x10EFC, *0x113BB..0x113C0, 0x113CE,
     0x113D0, 0x113D2, *0x113E1..0x113E2, 0x11B60, *0x11B62..0x11B64, 0x11B66, 0x11F5A, *0x1611E..0x16129,
     *0x1612D..0x1612F, *0x1E5EE..0x1E5EF, 0x1E6E3, 0x1E6E6, *0x1E6EE..0x1E6EF, 0x1E6F5].each do |code|
      assert_equal 0, W.of(code.chr(Encoding::UTF_8)), code.to_s(16)
    end
  end

  test "consonant clusters of Indic scripts take a column for each consonant" do
    assert_equal 4, W.of("स्त्री")
    assert_equal 3, W.of("ক্ষ্ম")
    assert_equal ["स्", "त्", "री"], W.clusters("स्त्री").to_a
    assert_equal "स्त्", W.truncate("स्त्री", 3)
    assert_equal ["स्त्", "री"], W.wrap("स्त्री", 3)
    assert_equal 2, W.clusters("\u1100\u1100\u1161").sum { |cluster| W.of_cluster(cluster) }
    assert_equal ["\u1100\u1100\u1161"], W.clusters("\u1100\u1100\u1161").to_a
    assert_equal 2, W.of("👨\u200D👩\u200D👧")
  end

  test "a canvas draws what follows a consonant cluster after it" do
    canvas = Kudamono::Canvas.new(6, 1)
    canvas.write(0, 0, "स्त्रीx")
    previous = canvas.diff(nil)
    assert_include previous, "x"
    assert_equal "x", canvas.send(:rows)[0][4].char
  end

  test "a skin tone after what is no emoji is drawn on its own" do
    assert_equal 8, W.of("🏻 🏼 🏽")
    assert_equal 3, W.of("a🏽")
    assert_equal 3, W.of("\u0600漢")
    assert_equal ["a", "🏽"], W.clusters("a🏽").to_a
    assert_equal ["☝🏽", "👍🏽", "🇧🇷"].map { 2 }, ["☝🏽", "👍🏽", "🇧🇷"].map { |text| W.of(text) }
    assert_equal ["a 🏽"], W.wrap("a 🏽", 4)
    assert_equal "a", W.truncate("a🏽", 2)
  end

  test "the Ahom medial ra, a spacing mark, takes a column on any Ruby" do
    assert_equal 1, W.of("\u{1171E}")
  end
end

class WidthTrimTest < Test::Unit::TestCase
  W = Kudamono::Width
  BREAKABLE = [" ", "\u1680", "\u2000", "\u2006", "\u2008", "\u200A", "\u205F", "\u3000"].freeze
  NO_BREAK = ["\u00A0", "\u2007", "\u202F"].freeze

  test "a cut line loses the spaces before the cut, but no no-break ones" do
    BREAKABLE.each { |space| assert_equal ["ab", ""], W.elide("ab#{space * 2}cdefgh", 5), space.dump }
    NO_BREAK.each { |space| assert_equal ["ab#{space}", ""], W.elide("ab#{space}cdefgh", 4), space.dump }
    assert_equal ["", ""], W.elide(" " * 9, 4)
    assert_equal ["", ""], W.elide("\u3000" * 9, 5)
    assert_nil W.elide("", 4)
  end

  test "a wrapped line loses the spaces at its break, but no no-break ones" do
    BREAKABLE.each { |space| assert_equal "ab", W.wrap("ab#{space}cdefgh", 4).first, space.dump }
    NO_BREAK.each { |space| assert_equal ["ab#{space}", "cdef"], W.wrap("ab#{space} cdef", 5), space.dump }
    assert_equal ["   "], W.wrap("   ", 5)
    assert_equal [""], W.wrap("", 5)
  end
end

class WidthCjkWrapTest < Test::Unit::TestCase
  W = Kudamono::Width

  test "clean keeps tabs only when asked, and drops the other controls" do
    assert_equal "a\tb\nc", W.clean("a\tb\a\vc", tabs: true)
    assert_equal "a b", W.clean("a\tb")
  end

  test "wrap breaks between Chinese and Japanese characters" do
    assert_equal ["abc 日本語", "日本語日本"], W.wrap("abc 日本語日本語日本", 10)
    assert_equal ["ひら", "がな"], W.wrap("ひらがな", 4)
    assert_equal ["カタ", "カナ"], W.wrap("カタカナ", 5)
    assert_equal ["abc", "日"], W.wrap("abc日", 4)
    assert_equal ["日本", "abc"], W.wrap("日本abc", 5)
  end

  test "wrap does not start a line with closing punctuation or small kana" do
    assert_equal ["日本", "語。日", "本"], W.wrap("日本語。日本", 6)
    "、。，．・：；？！ー々）」』】〕〉》］｝’”…ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ,.!?:;)]}".each_char do |mark|
      lines = W.wrap("日本#{mark}", 4)
      assert_equal ["日", "本#{mark}"], lines, mark.dump
    end
  end

  test "wrap does not end a line with opening punctuation" do
    "（「『【〔〈《［｛‘“([{".each_char do |mark|
      assert_equal ["日", "#{mark}本"], W.wrap("日#{mark}本", W.of("日#{mark}")), mark.dump
    end
  end

  test "no line starts with halfwidth punctuation, small kana, iteration marks or units" do
    "｡､･｣ｰｧｨｩｪｫｬｭｮｯゝゞヽヾゕゖㇰㇿ〜～％%℃°‰〟｠〙〗".each_char do |char|
      assert_false Kudamono::Width.break_between?("あ", char), char
    end
    assert_equal %w[いすゞ いすゞ].join, Kudamono::Width.wrap("いすゞいすゞ", 6).join
    assert_equal ["い", "すゞ"], Kudamono::Width.wrap("いすゞ", 4)
    assert_false Kudamono::Width.wrap("ﾃｽﾄﾃｽﾄ｡ﾃｽﾄ", 6).any? { |line| line.start_with?("｡") }
  end

  test "no line ends with a halfwidth or double opening bracket" do
    "｢〝｟〘〖".each_char { |char| assert_false Kudamono::Width.break_between?(char, "あ"), char }
    assert_false Kudamono::Width.wrap("ｱｱｱ｢ｱ｣", 4).any? { |line| line.end_with?("｢") }
  end

  test "wrap keeps breaking Hangul and Latin at spaces" do
    assert_equal ["한글", "한글"], W.wrap("한글 한글", 6)
    assert_equal ["ab", "한글"], W.wrap("ab 한글", 5)
    assert_equal ["a", "bcd"], W.wrap("a bcd", 4)
    assert_equal ["ab", "cd（e", "f）"], W.wrap("ab cd（ef）", 5)
  end

  test "wrap does not break at a no-break space or word joiner next to them" do
    ["\u00A0", "\u2007", "\u202F", "\u2060"].each do |glue|
      assert_equal ["a", "1#{glue}円"], W.wrap("a 1#{glue}円", 4), glue.dump
    end
  end

  test "wrap never cuts inside a cluster" do
    ["か\u3099", "葛\u{E0100}"].each do |cluster|
      assert_equal [cluster * 2, cluster], W.wrap(cluster * 3, 5), cluster.dump
    end
  end

  test "wrap chops what cannot be broken and does not fit a line" do
    assert_equal ["日。", "。。"], W.wrap("日。。。", 4)
  end

  test "wrap stays quick on long and hostile Japanese" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ["日" * 30_000, "日#{"。" * 30_000}", "（" * 30_000 + "日", "日\u200B" * 15_000, "#{" " * 30_000}#{"日" * 100}"]
      .each { |text| [2, 80, 500_000].each { |columns| W.wrap(text, columns) } }
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 5
  end

  test "no line starts with marks that belong to what they follow" do
    "‼⁇⁈⁉‥〻゠゛゜‐–/／-»›".each_char { |mark| assert_false W.break_between?("字", mark), mark }
    assert_equal ["漢", "字‼", "漢字"], W.wrap("漢字‼漢字", 4)
  end

  test "no line ends with an opening guillemet" do
    "«‹".each_char { |mark| assert_false W.break_between?(mark, "字"), mark }
  end

  test "wrap breaks between fullwidth punctuation and Latin words" do
    assert_equal ["漢字。", "Ruby"], W.wrap("漢字。Ruby", 6)
    assert_equal ["Ruby", "「漢", "字」"], W.wrap("Ruby「漢字」", 6)
    assert_equal ["漢字！", "Go"], W.wrap("漢字！Go", 6)
  end

  test "no line ends with a currency or number sign, away from its amount" do
    "$＄£￡¥￥€￦₩№".each_char do |sign|
      assert_false W.break_between?(sign, "五"), sign
      assert W.break_between?("は", sign), sign
    end
    assert_equal ["値段は", "￥五百円"], W.wrap("値段は￥五百円", 8)
  end

  test "no line starts with a unit sign" do
    "¢￠℉′″‱".each_char { |sign| assert_false W.break_between?("百", sign), sign }
    assert_equal ["約", "百￠", "です"], W.wrap("約百￠です", 4)
  end

  test "no line starts with the interpunct of Chinese names" do
    "\u00B7\u2027".each_char do |dot|
      assert_false W.break_between?("翰", dot), dot.dump
      assert W.break_between?(dot, "史"), dot.dump
    end
    assert_equal ["約", "翰·", "史密", "斯"], W.wrap("約翰·史密斯", 4)
  end

  test "a line does not end in an opening white square bracket or start with its closing one or quote" do
    assert_equal ["漢", "〚漢〛", "漢〞"], W.unbreakable_parts("漢〚漢〛漢〞")
  end

  test "small forms stay with what they follow or open" do
    "﹐﹑﹒﹔﹕﹖﹗﹚﹜﹞﹪".each_char { |mark| assert_false W.break_between?("字", mark), mark }
    "﹙﹛﹝﹩".each_char { |mark| assert_false W.break_between?(mark, "字"), mark }
  end

  test "no line ends with any currency sign that goes before its amount" do
    "₹₽₿₺₫₱\u20C1".each_char do |sign|
      assert_false W.break_between?(sign, "五"), sign.dump
      assert W.break_between?("は", sign), sign.dump
    end
    assert_equal ["漢", "₹五", "百"], W.unbreakable_parts("漢₹五百")
  end

  test "no line starts with a currency sign that goes after its amount" do
    "₧₶₻₾\u20C0".each_char do |sign|
      assert_false W.break_between?("百", sign), sign.dump
      assert W.break_between?(sign, "五"), sign.dump
    end
  end

  test "no line breaks on either side of a straight quote next to Chinese or Japanese" do
    ["\"", "'"].each do |quote|
      text = "漢#{quote}漢字#{quote}漢"
      assert_equal ["漢#{quote}漢", "字#{quote}漢"], W.unbreakable_parts(text), quote
    end
    assert_equal ["say", "\"ab\"", "now"], W.wrap("say \"ab\" now", 4)
  end
end
