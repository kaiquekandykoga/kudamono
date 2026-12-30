# frozen_string_literal: true

require "test_helper"

class AnsiTest < Test::Unit::TestCase
  def parse(value) = Kudamono::Ansi.parse(value)

  test "text is what clean gives, whatever is in it" do
    ["", "ab", "a\tb\r\nc", "\e[2J\e]0;x\a\e(Bok", "a\e\e[m[31mb", "\e[31", "caf\xC3".b, 42, nil,
     "a\u0085b", "\e]8;;http://x\e\\link"].each do |value|
      assert_equal Kudamono::Width.clean(value), parse(value).map(&:first).join, value.inspect
    end
  end

  def overrides(codes) = parse("\e[#{codes}mx").last.last

  test "named colours set the foreground and background" do
    { "31" => { fg: :red }, "37" => { fg: :white }, "44" => { bg: :blue }, "90" => { fg: :bright_black },
      "97" => { fg: :bright_white }, "100" => { bg: :bright_black }, "107" => { bg: :bright_white } }.each do |codes, expected|
      assert_equal expected, overrides(codes), codes
    end
    assert_equal [["a", {}], ["b", { fg: :green }]], parse("a\e[32mb")
  end

  test "attribute codes set and drop, and several apply in order" do
    { "1" => { bold: true }, "2" => { dim: true }, "3" => { italic: true }, "4" => { underline: true },
      "21" => { underline: :double }, "7" => { reverse: true }, "4:3" => { underline: :curly }, "4;4:0" => {},
      "1;2;22" => {}, "3;23" => {}, "4;24" => {}, "7;27" => {}, "31;44;39" => { bg: :blue },
      "31;44;49" => { fg: :red }, "1;31;0" => {}, "31;" => {}, "0;1;31" => { bold: true, fg: :red } }.each do |codes, expected|
      assert_equal expected, overrides(codes), codes
    end
    assert_equal({}, parse("\e[31m\e[mx").last.last)
    assert_equal [["a", { bold: true }], ["b", { bold: true, fg: :red }]], parse("\e[1ma\e[31mb")
    assert_equal({}, parse("\e[>4;1m\e[1$mx").last.last)
  end

  test "256 and true colours, with semicolons or colons" do
    { "38;5;0" => { fg: 0 }, "48;5;255" => { bg: 255 }, "38;2;1;2;255" => { fg: "#0102ff" },
      "48;2;0;0;0" => { bg: "#000000" }, "38:5:9" => { fg: 9 }, "48:2:1:2:3" => { bg: "#010203" },
      "38:2::1:2:3" => { fg: "#010203" }, "38;5;1;1" => { fg: 1, bold: true },
      "38;2;1;2;3;4" => { fg: "#010203", underline: true } }.each do |codes, expected|
      assert_equal expected, overrides(codes), codes
    end
  end

  test "the underline colour is read with semicolons or colons, and 59 drops it" do
    { "58;5;1" => 1, "58;2;1;2;3" => "#010203", "58:5:1" => 1, "58:2::1:2:3" => "#010203" }.each do |codes, colour|
      assert_equal({ underline_colour: colour, italic: true }, overrides("#{codes};3"), codes)
      assert_equal({}, overrides("#{codes};59"), codes)
    end
  end

  test "underlines have kinds, and strike is set and dropped" do
    { "4:1" => { underline: true }, "4:2" => { underline: :double }, "4:4" => { underline: :dotted },
      "4:5" => { underline: :dashed }, "4:3;24" => {}, "4:3;4" => { underline: true },
      "9" => { strike: true }, "9;29" => {} }.each do |codes, expected|
      assert_equal expected, overrides(codes), codes
    end
  end

  test "unknown, missing and out of range values are ignored and break nothing after them" do
    ["5", "6", "99", "1000", "9999999999999999999999", "4:9", "31:1", "38", "38;5", "38;5;", "38;5;256",
     "38;5;99999999999999999999", "38;2", "38;2;1;2", "38;2;1;2;", "38;2;256;0;0", "38:5", "38:5:", "38:2:1:2",
     "38:9:1", "58"].each do |codes|
      assert_equal({}, overrides(codes), codes)
    end
    { "38;5;256;3" => {}, "38;2;999;0;0;3" => {}, "38;5;;3" => {}, "38:5:300;3" => {}, "99;3" => {},
      "38;7;3" => { reverse: true } }.each do |codes, rest|
      assert_equal({ italic: true }.merge(rest), overrides("#{codes};3"), codes)
    end
  end

  test "hostile input is handled, keeps the text and never raises" do
    ["\e[#{"9" * 200_000}mx", "\e[#{"1;" * 200_000}mx", "\e[#{"38;" * 100_000}mx", "\e[#{":" * 100_000}mx",
     "\e[1mx" * 100_000, "\e[" * 100_000, "\xFF\e[31m\xFF".b].each do |text|
      assert_equal Kudamono::Width.clean(text), parse(text).map(&:first).join
    end
  end

  test "text is what clean gives with 8-bit sequences too" do
    ["\u009B31mred\u009B0m.", "a\u009D0;t\u009Cb", "\u0090q\u009Cx", "\u009B1", "\u009Da\nb", "\u009C",
     "\e[31ma\u009B32mb"].each do |value|
      assert_equal Kudamono::Width.clean(value), parse(value).map(&:first).join, value.inspect
    end
    assert_equal "red.", parse("\u009B31mred\u009B0m.").map(&:first).join
  end

  test "text is what clean gives for overstruck text too" do
    ["N\bNA\bA", "\e[31m_\b\e[32mx\bx", "a\e[1m\bb"].each do |value|
      assert_equal Kudamono::Width.clean(value), parse(value).map(&:first).join, value.inspect
    end
  end

  test "8-bit SGR sequences colour as the 7-bit ones do" do
    assert_equal [["red", { fg: :red }], [".", {}]], parse("\u009B31mred\u009B0m.")
  end

  test "text is what clean gives with carriage returns anywhere" do
    ["a\rb", "\ra\r", "a\r\nb", "a\r\e[0m\nb", "a\e[31m\rb", "a\r\e[31mb", "a\r\e[0m", "\e[31mred\a\r\x7F\u009B",
     "a\e\r[31mb", "a\e]0;x\ry\ab", "a\r\e\r\eb", "a\u009B\r1mb", "a\r\r\e[1m\r b"].each do |value|
      assert_equal Kudamono::Width.clean(value), parse(value).map(&:first).join, value.inspect
    end
    assert_equal [["a", {}], ["\nb", { fg: :red }]], parse("a\r\e[31mb")
  end

  def assert_runs(expected, text)
    assert_equal expected, parse(text), text.dump
    assert_equal Kudamono::Width.clean(text), expected.map(&:first).join, text.dump
  end

  test "a full reset resets the colours" do
    assert_runs [["red", { fg: :red }], ["x", {}]], "\e[31mred\ecx"
  end

  test "a soft reset resets the colours" do
    assert_runs [["red", { fg: :red }], ["x", {}]], "\e[31mred\e[!px"
    assert_runs [["red", { fg: :red }], ["x", {}]], "\e[31mred\u009B!px"
  end

  test "colours are saved with the cursor and restored with it" do
    assert_runs [["red", { fg: :red }], ["x", {}]], "\e7\e[31mred\e8x"
    assert_runs [["a", { bold: true }], ["b", { bold: true, fg: :red }], ["c", { bold: true }]],
                "\e[1ma\e7\e[31mb\e8c"
    assert_runs [["red", { fg: :red }], ["x", {}]], "\e[31mred\e8x"
    assert_runs [["red", { fg: :red }], ["\nx", {}]], "\e[s\e[31mred\e[ux"
    assert_runs [["a", {}], ["|", {}], ["\n/", {}]], "a\e[s|\e[u/"
    assert_runs [["a", { fg: :red }], ["b", { fg: :red }]], "\e[31ma\e[?ub"
    assert_runs [["x", {}]], "\e[31m\e7\ec\e8x"
  end
end
