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

  # What Ansi reads has to stay what clean gives.
  def assert_clean(expected, *texts)
    texts.each do |text|
      assert_equal expected, W.clean(text), text.dump
      assert_equal expected, Kudamono::Ansi.parse(text).map(&:first).join, text.dump
    end
  end

  def assert_linear(*parts) = parts.each { |part| assert_quick(part * 20_000) }

  test "backspaces then erasing to the end of the line take the characters back" do
    assert_clean "ls -l", "ls -x\b\e[Kl", "ls -x\b\e[0Kl", "ls -x\b\u009BKl"
    assert_clean "xy", "abc\b\b\b\e[Kxy"
    assert_clean "x", "abc\e[3D\e[Kx"
    assert_clean "abxl", "ab\e[Kxl", "ab\e[m\b\b\e[Kxl".sub("\b\b\e[K", "\e[K")
    assert_clean "abl", "ab\b\b\b\e[Kl"
    assert_clean "abl", "ab\b\e[1Kl", "ab\b\e[2Kl"
    assert_linear("ab\b\e[K", "\b\e[K", "a\b\b\e[0K")
  end

  test "backspaces then erasing to the end of the screen take the characters back" do
    assert_clean "xy", "abc\b\b\b\e[Jxy", "abc\b\b\b\e[0Jxy"
    assert_clean "abl", "ab\b\e[2Jl"
    assert_linear("ab\b\e[J", "\b\e[0J")
  end

  test "backspaces then erasing that many characters take them back" do
    assert_clean "de", "abc\b\b\b\e[3Xde", "abc\b\b\b\e[9Xde"
    assert_clean "abd", "abc\b\e[Xd", "abc\b\e[0Xd"
    assert_clean "abcde", "abc\b\b\b\e[2Xde"
    assert_linear("ab\b\e[X", "\b\b\e[2X")
  end

  test "text blanked with spaces is gone" do
    assert_clean "xy", "abc\b\b\b   \b\b\bxy"
    assert_clean "", "abc\b\b\b   \b\b\b"
    assert_clean "Loadidone", "Loading 10%#{"\b" * 6}#{" " * 6}#{"\b" * 6}done"
    assert_clean "a   xy", "a\b\b\b   \b\b\bxy"
    assert_linear("abc\b\b\b   \b\b\b", "\b\b\b   ", "\b\b\b \b\b\b")
    assert_quick("#{"a" * 60_000}#{"\b\b\b   \b\b\b" * 20_000}")
  end

  test "a colour between backspaces and what is printed over them" do
    assert_clean "11%", "10%\b\b\b\e[32m11%", "10%\b\b\b\e[32m\e[1m11%"
    assert_equal [["11%", { fg: :green }]], Kudamono::Ansi.parse("10%\b\b\b\e[32m11%")
    assert_clean "10%1", "10%\b\b\b\e[32m1"
    assert_linear("ab\b\b\e[m", "\b\b\e[m", "\e[m\b\b")
    assert_quick("\b\b#{"\e[m" * 20_000}ab")
  end

  test "a colour between one backspace and what is printed over it" do
    assert_clean "-", "|\b\e[33m/\b\e[31m-"
    assert_clean "a ", "a\b\e[33m "
    assert_clean "a", "a\b\e[33m"
    assert_linear("a\b\e[m", "|\b\e[33m")
  end

  test "a line cleared with spaces between carriage returns leaves no blank line" do
    assert_clean "100%\nDone", "100%\r     \rDone"
    assert_clean "a", "a\r   \r"
    assert_clean "a\nb", "a\r   \r\nb"
    assert_clean "a\n   \nb", "a\r \e[m  \rb"
    assert_linear("a\r   \r", "\r ", "\r   ")
    assert_quick("\r#{" " * 100_000}x")
  end

  test "HPR moves forward and HPA to a column" do
    assert_clean "a   b", "a\e[3ab"
    assert_clean "foo#{" " * 16}[ OK ]", "foo\e[20`[ OK ]"
    assert_linear("a\e[3a", "a\e[20`")
  end

  test "VPR moves down" do
    assert_clean "a\nb", "a\e[eb"
    assert_linear("a\e[e")
  end

  test "moving to the next tab leaves a space for each" do
    assert_clean "a b", "a\e[Ib"
    assert_clean "a   b", "a\e[3Ib"
    assert_linear("a\e[9I")
  end

  test "the 8-bit index breaks the line" do
    assert_clean "a\nb", "a\u0084b"
    assert_clean "a\n     b", "a\u0084\e[5Cb"
    assert_linear("a\u0084")
  end

  test "moving up breaks the line, once" do
    assert_clean "abc\ndef", "abc\e[Adef"
    assert_clean "a\n b", "a\n\e[A b"
    assert_linear("a\e[A")
  end

  test "moving to the previous line breaks the line" do
    assert_clean "abc\ndef", "abc\e[Fdef"
    assert_linear("a\e[F")
  end

  test "moving forward past the end after a carriage return pads the text" do
    assert_clean "start#{" " * 15}[OK]", "start\r\e[20C[OK]", "start\r\r\e[20C[OK]", "start\r\e[10C\e[10C[OK]"
    assert_clean "start[OK]", "start\r\e[5C[OK]"
    assert_clean "start\n  [OK]", "start\r\e[2C[OK]"
    assert_clean "start\n#{" " * 20}[OK]", "start\r\e[K\e[20C[OK]", "start\r\n\e[20C[OK]", "start\eE\e[20C[OK]"
    assert_equal [["ab", {}], ["   c", { fg: :red }]], Kudamono::Ansi.parse("ab\r\e[31m\e[5Cc")
    assert_linear("a\r\e[99C", "\r\e[C", "é\r\e[m\e[9C")
  end

  test "moving to a column past the end after a carriage return pads the text" do
    assert_clean "start#{" " * 14}[OK]", "start\r\e[20G[OK]", "start\r\e[20`[OK]", "start\e[G\e[20G[OK]"
    assert_clean "start\n  [OK]", "start\r\e[3G[OK]"
    assert_linear("a\r\e[99G", "a\e[G\e[9G")
  end

  test "moving back past the start of the line is a carriage return" do
    assert_clean "1%\n2%\n3%", "1%\e[1000D2%\e[1000D3%"
    assert_clean "ab\ncd", "ab\e[3Dcd"
    assert_linear("a\e[9D", "ab\e[1000D")
  end

  test "moving back to the start past a sequence is a carriage return" do
    assert_clean "10%\n11%", "\e[32m10%\e[0m\e[3D11%", "10%\e[m\e[D\e[D\e[D11%"
    assert_clean "11%", "\e[32m10%\e[3D11%"
    assert_linear("a\e[m\e[D", "\e[ma\e[D")
  end

  test "the window title of tmux and screen is dropped" do
    assert_clean "prompt", "\ektitle\e\\prompt", "\ektitle\u009Cprompt"
    assert_clean "foo", "\ekfoo"
    assert_clean "a\nb", "\eka\nb\e\\"
    assert_linear("\ek", "\eka\e\\", "\ek\u0090")
  end

  test "shift out and shift in switch line drawing" do
    assert_clean "┌─┐ ok", "\e)0\u000Elqk\u000F ok"
    assert_clean "│", "\e(0\u000Fx\u000E\e(B"
    assert_clean "ab", "a\u000Eb"
    assert_clean "q│q", "\e)0q\u000Ex\u000Fq"
    assert_linear("\e)0\u000Ex\u000F", "\e)0\u000E", "\u000E\u000F\e[m")
  end

  test "cleaning stays quick when a carriage return is taken back over and over" do
    ["\r\e[99C\u0600", "1\uFE0F\r\e[99C", "\r\e[31m", "\r\e[31m\e[99C\u0600"].each do |part|
      assert_quick(part * 40_000)
    end
  end
end
