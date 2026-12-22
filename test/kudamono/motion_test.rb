# frozen_string_literal: true

require "test_helper"

class MotionTest < Test::Unit::TestCase
  W = Kudamono::Width

  def assert_quick(text)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    W.clean(text)
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2, text[0, 20].dump
  end

  test "moving to the first column is a carriage return" do
    assert_equal "50%\n60%\n70%", W.clean("50%\e[1G60%\e[G70%")
    assert_equal "a\nb", W.clean("a\u009B0Gb")
    assert_equal "a\nb", W.clean("\e[Ga\e[001Gb")
    assert_equal "a", W.clean("\e[Ga\e[1G")
  end


  test "restoring a saved cursor is a carriage return" do
    assert_equal "a|\n/", W.clean("a\e[s|\e[u/")
    assert_equal "ab", W.clean("a\e[?ub")
  end


  test "next line sequences break the line once" do
    assert_equal "a\nb\nc", W.clean("a\eEb\e[2Ec")
    assert_equal "a", W.clean("\eEa\eE")
  end


  test "moving down breaks the line" do
    assert_equal "a\nb\nc", W.clean("a\e[Bb\eDc")
    assert_equal "ab", W.clean("a\e[2;5Hb")
  end


  test "moving forward leaves spaces" do
    assert_equal "OS:          macOS", W.clean("OS:\e[10CmacOS")
    assert_equal "a b c", W.clean("a\e[Cb\e[0Cc")
    assert_equal "a#{" " * 255}b", W.clean("a\e[#{"9" * 50}Cb")
  end


  test "moving to a later column pads up to it" do
    assert_equal "foo#{" " * 16}[ OK ]", W.clean("foo\e[20G[ OK ]")
    assert_equal "x\n世界  |", W.clean("x\n\e[31m世界\e[m\e[7G|")
    assert_equal "ab\nc d", W.clean("ab\rc\e[3Gd")
    assert_equal "abcd|", W.clean("abcd\e[3G|")
    assert_equal "a  bb  c", W.clean("a\e[4Gbb\e[8Gc")
    ["\e[255G", "x\e[255G", "世\e[2G", "\n\e[255G", "\b\e[9G"].each { |part| assert_quick(part * 20_000) }
  end


  test "moving back is that many backspaces" do
    assert_equal "-", W.clean("|\e[1D/\e[D-")
    assert_equal "ab", W.clean("\e[9Dab")
  end


  test "repeating prints the previous character again" do
    assert_equal "-" * 10, W.clean("-\e[9b")
    assert_equal "a世世世", W.clean("a世\e[2b")
    assert_equal "a-", W.clean("a\e[m\e[9b-\e[m\e[9b")
    assert_equal "ab", W.clean("\e[9ba\n\e[9bb").delete("\n")
    assert_equal "-" * 256, W.clean("-\e[99999999999b")
    assert_equal "a" + "\u0301" * 40, W.clean("a" + "\u0301" * 40 + "\e[255b")
  end


  test "line drawing letters are read as the lines they stand for" do
    assert_equal "┌─┐", W.clean("\e(0lqk\e(B")
    assert_equal "q ─│ q", W.clean("q \e(0qx\e)0\e(A q")
    assert_equal "┘└┼├┤┴┬▒◆·°±≤≥π≠£⎺⎻⎼⎽", W.clean("\e(0jmntuvwa`~fgyz{|}oprs")
    assert_equal "AB 1", W.clean("\e(0AB 1")
    assert_equal [["─", { fg: :red }], ["q", {}]], Kudamono::Ansi.parse("\e(0\e[31mq\e[0m\e(Bq")
  end


  test "several backspaces print over what is before them" do
    assert_equal "11%", W.clean("10%\b\b\b11%")
    assert_equal "12%", W.clean("10%\b\b\b11%\b\b\b12%")
    assert_equal "xyz", W.clean("abc\b\b\bxyz")
    assert_equal "> 11%", W.clean("> 10%\e[3D11%")
    assert_equal "11%   |", W.clean("10%\e[3D11%\e[7G|")
    assert_equal "abcx", W.clean("abc\b\b\bx")
    assert_equal "axy", W.clean("a\b\bxy")
    assert_equal "abcd", W.clean("ab\e[m\b\bcd")
    assert_equal "abcd", W.clean("ab\b\bc\e[md")
    assert_equal "ab\ncd", W.clean("ab\n\b\bcd")
    ["ab\b\b", "\b\b", "a\b\bx", "a\e[2D", "\e[255D", "#{"a" * 20_000}#{"\b\bab" * 20_000}#{"\b" * 20_000}"]
      .each_with_index do |part, index|
        assert_quick(index < 5 ? part * 20_000 : part)
      end
  end


  test "a rubbed out character is gone" do
    assert_equal "abd", W.clean("abc\b \bd")
    assert_equal "a", W.clean("abc\b \b\b \b")
    assert_equal "ab", W.clean("abc\e[D \e[D")
    ["漢\b \b\b \b", "漢\b\b  \b\b"].each { |text| assert_equal "", W.clean(text), text.dump }
    assert_equal "ax", W.clean("a漢\b \b\b \bx")
    assert_equal "a ", W.clean("a\b ")
    assert_equal "a ", W.clean("a \b")
    ["a\b \b", "\b \b", "ab\b\b  \b\b", "#{"a" * 20_000}#{"\b \b" * 20_000}"]
      .each_with_index do |part, index|
        assert_quick(index < 3 ? part * 20_000 : part)
      end
  end
end
