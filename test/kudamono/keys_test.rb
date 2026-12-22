# frozen_string_literal: true

require "test_helper"

class KeysTest < Test::Unit::TestCase
  def keys = @keys ||= Kudamono::Keys.new

  def feed(bytes) = keys.feed(bytes)

  test "printable characters are strings" do
    assert_equal ["a", "B", " ", "é", "世"], feed("aB é世")
  end

  test "control bytes are symbols" do
    assert_equal %i[enter enter tab backspace backspace ctrl_a ctrl_d ctrl_z ctrl_space ctrl_backslash],
                 feed("\r\n\t\x7F\b\x01\x04\x1A\x00\x1C")
  end

  test "multibyte characters split across feeds" do
    bytes = "世".b
    assert_equal [], feed(bytes[0])
    assert_equal [], feed(bytes[1])
    assert_equal ["世"], feed(bytes[2])
  end

  test "invalid bytes are dropped without stalling" do
    assert_equal ["a", "b"], feed("a\xFF\x80\xC3b".b)
    assert_equal ["c"], feed("\xE0\x80\x80\xC2\x9Bc".b)
  end

  test "arrows and editing keys in CSI and SS3 form" do
    assert_equal %i[up down right left home end], feed("\e[A\e[B\e[C\e[D\e[H\e[F")
    assert_equal %i[up down right left home end], feed("\eOA\eOB\eOC\eOD\eOH\eOF")
    assert_equal %i[home insert delete end page_up page_down home end shift_tab enter],
                 feed("\e[1~\e[2~\e[3~\e[4~\e[5~\e[6~\e[7~\e[8~\e[Z\eOM")
  end

  test "function keys" do
    assert_equal %i[f1 f2 f3 f4], feed("\eOP\eOQ\eOR\eOS")
    assert_equal %i[f1 f2 f3 f4], feed("\e[11~\e[12~\e[13~\e[14~")
    assert_equal %i[f5 f6 f7 f8 f9 f10 f11 f12],
                 feed("\e[15~\e[17~\e[18~\e[19~\e[20~\e[21~\e[23~\e[24~")
    assert_equal %i[f1], feed("\e[1;2P")
  end

  test "Linux console function keys" do
    assert_equal %i[f1 f2 f3 f4 f5], feed("\e[[A\e[[B\e[[C\e[[D\e[[E")
  end

  test "Linux console function keys split at any byte" do
    bytes = "\e[[A"
    (1...bytes.bytesize).each do |at|
      assert_equal [], feed(bytes.byteslice(0, at))
      assert_equal [:f1], feed(bytes.byteslice(at..))
    end
  end

  test "other bytes after the Linux console prefix are kept" do
    assert_equal ["z"], feed("\e[[z")
    assert_equal [:up], feed("\e[[\e[A")
  end

  test "modifiers on special keys are ignored" do
    assert_equal %i[up delete], feed("\e[1;5A\e[3;2~")
  end

  test "sequences split across feeds" do
    assert_equal [], feed("\e")
    assert_equal [], feed("[")
    assert_equal [], feed("5")
    assert_equal [:page_up], feed("~")
  end

  test "unknown sequences are consumed silently" do
    assert_equal ["a"], feed("\e[99~\e[?1;2c\e[<0;1;1M\eOza")
  end

  test "a broken sequence does not swallow what follows" do
    assert_equal [:enter, :up], feed("\e[1\r\e[A")
    assert_equal ["a"], feed("\e[#{"1" * 100}~a").last(1)
  end

  test "alt line feed is alt enter" do
    assert_equal %i[alt_enter], feed("\e\n")
  end

  test "alt combinations" do
    assert_equal %i[alt_x alt_X alt_é alt_space alt_enter alt_backspace], feed("\ex\eX\eé\e \e\r\e\x7F")
  end

  test "a lone escape resolves on flush" do
    assert_equal [], feed("\e")
    assert_equal [:esc], keys.flush
    assert_equal [], keys.flush
    assert_equal ["a"], feed("a")
  end

  test "double escape" do
    assert_equal [:esc], feed("\e\e")
    assert_equal [:esc], keys.flush
  end

  test "flush resolves alt bracket and alt O and drops half sequences" do
    feed("\e[")
    assert_equal [:"alt_["], keys.flush
    feed("\eO")
    assert_equal [:alt_O], keys.flush
    feed("\e[1;")
    assert_equal [], keys.flush
    feed("\e[[")
    assert_equal [], keys.flush
    assert_equal ["a"], feed("a")
  end

  test "knows when it holds an unfinished escape sequence" do
    assert_false keys.pending_escape?
    ["\e", "[", "1;"].each do |bytes|
      feed(bytes)
      assert_true keys.pending_escape?
    end
    feed("5A")
    assert_false keys.pending_escape?
  end

  test "an unfinished character is not an unfinished escape sequence" do
    feed("世".b[0])
    assert_false keys.pending_escape?
  end

  def paste(text) = Kudamono::Keys::Paste.new(text)

  test "a paste is one value and nothing inside it is a key" do
    assert_equal [paste("q\t\e[A\x03\e[200~\e")], feed("\e[200~q\t\e[A\x03\e[200~\e\e[201~")
    assert_equal ["a"], feed("a")
  end

  test "keys around pastes keep their order" do
    assert_equal ["a", paste("b"), :up, paste("c"), "d"], feed("a\e[200~b\e[201~\e[A\e[200~c\e[201~d")
  end

  test "an empty paste is still a paste, and an end marker alone is ignored" do
    assert_equal [paste("")], feed("\e[200~\e[201~")
    assert_equal ["a", "b"], feed("a\e[201~b")
  end

  test "a paste may be split across feeds at any byte" do
    bytes = "x\e[200~é世\e[20q\e[201~y".b
    (0..bytes.bytesize).each do |first|
      (first..bytes.bytesize).each do |second|
        parts = [bytes.byteslice(0, first), bytes.byteslice(first...second), bytes.byteslice(second..)]
        assert_equal ["x", paste("é世\e[20q"), "y"], parts.flat_map { |part| feed(part) }, "split at #{first}, #{second}"
      end
    end
  end

  test "pasted text is valid UTF-8 with newlines as line feeds and nothing else changed" do
    assert_equal [paste("a\nb\nc\nd\n\ne\t\u0007\uFFFD")],
                 feed("\e[200~a\r\nb\rc\nd\n\re\t\x07\xFF\e[201~".b)
  end

  test "knows when it holds an unfinished paste, which is no escape sequence" do
    assert_false keys.pasting?
    ["\e[200~", "a", "\e[20"].each do |bytes|
      feed(bytes)
      assert_true keys.pasting?
      assert_false keys.pending_escape?
    end
    feed("1~")
    assert_false keys.pasting?
  end

  test "flush ends an unfinished paste, and later bytes are keys again" do
    feed("\e[200~\e[Aq\r")
    assert_equal [paste("\e[Aq\n")], keys.flush
    assert_false keys.pasting?
    assert_equal [], keys.flush
    assert_equal ["a", :ctrl_c], feed("a\x03")

    feed("\e[200~")
    assert_equal [paste("")], keys.flush
  end

  test "flush leaves a partial end marker out of the paste" do
    (1...6).each do |size|
      feed("\e[200~a~#{"\e[201~"[0, size]}")
      assert_equal [paste("a~")], keys.flush, "marker cut after #{size} bytes"
      assert_equal ["z"], feed("z")
    end
  end

  test "knows whether bytes would carry on the end marker of a paste" do
    feed("\e[200~ab")
    ["\e", "\e[20", "\e[201~"].each { |bytes| assert_true keys.continues_paste_end?(bytes), bytes.inspect }
    ["~", "x", "é", "\e[A", "\e[201~x"].each { |bytes| assert_false keys.continues_paste_end?(bytes), bytes.inspect }
    feed("\e[201")
    assert_true keys.continues_paste_end?("~")
    ["\e", "x"].each { |bytes| assert_false keys.continues_paste_end?(bytes), bytes.inspect }
  end

  test "modifiers on SS3 keys are ignored" do
    assert_equal %i[f1 up f4 f2], feed("\eO2P\eO5A\eO1;5S\eO12Q")
    assert_equal [:alt_O, "2", "z"], feed("\eO2z")
    assert_equal [:alt_O, "1", "2", "3", "P"], feed("\eO123P")
    assert_equal [:alt_O, "2"], feed("\eO2")
  end

  test "an escape before a special key is a modifier, and ignored" do
    assert_equal %i[up up delete shift_tab up f1], feed("\e\e[A\e\eOA\e\e[3~\e\e[Z\e\e[1;3A\e\eO3P")
    assert_false keys.pending_escape?
  end

  test "an escape before anything else is still a key" do
    assert_equal [:esc, :"alt_["], feed("\e\e[") + keys.flush
    assert_equal [:esc], feed("\e\e[1;")
    assert_equal [:up], feed("3A")
    assert_equal [:esc, paste("x")], feed("\e\e[200~x\e[201~")
    assert_equal [:esc, :alt_a], feed("\e\ea")
    assert_equal [:esc], feed("\e\e[99~")
  end

  test "the final byte of an overlong sequence goes with it" do
    assert_equal ["z"], feed("\e[#{"1;" * 20}mz")
    assert_equal ["z"], feed("\e[#{"1;" * 20}\rz").last(1)
  end

  test "an escape before a Linux console function key is ignored" do
    assert_equal %i[f1 f5], feed("\e\e[[A\e\e[[E")
  end

  test "rxvt shifted arrows are arrows" do
    assert_equal %i[up down right left up left], feed("\e[a\e[b\e[c\e[d\e\e[a\e\e[d")
  end

  test "rxvt control arrows are arrows" do
    assert_equal %i[up down right left up left], feed("\eOa\eOb\eOc\eOd\e\eOa\e\eOd")
  end

  test "rxvt modified editing keys end in a dollar, caret or at sign" do
    assert_equal [:delete, "a", "b"], feed("\e[3$ab")
    assert_equal %i[delete home insert delete], feed("\e[3^\e[7@\e[2$\e\e[3$")
  end

  test "a dollar after anything but one known number is part of a longer sequence" do
    assert_equal ["a"], feed("\e[?2026;2$y\e[4;2$y\e[99$y\e[3;5^\e[99@a")
  end

  test "xterm modifyOtherKeys sequences are the keys they stand for" do
    assert_equal [:enter, :tab, :esc, :backspace, :backspace, " "],
                 feed([13, 9, 27, 127, 8, 32].map { |code| "\e[27;5;#{code}~" }.join)
    assert_equal %i[alt_enter shift_tab], feed("\e[27;2;13~\e[27;3;13~\e[27;2;9~").last(2)
    assert_equal %i[alt_tab esc alt_space alt_backspace], feed("\e[27;3;9~\e[27;3;27~\e[27;3;32~\e[27;3;127~")
    assert_equal ["a"], feed("\e[27;5;99~\e[27;5~\e[27~a")
  end

  test "CSI u sequences are the keys they stand for" do
    assert_equal [:enter, :tab, :backspace, " ", :shift_tab], feed("\e[13;2u\e[9;5u\e[127;5u\e[32;2u\e[9;2u")
    assert_equal %i[enter esc alt_enter], feed("\e[13u\e[27u\e[13;3u")
    assert_equal ["a"], feed("\e[99;5u\e[u\e[?1u\e[13;2:3u\e[13;2;1ua")
  end

  test "a whole OSC, DCS, SOS, PM or APC string from the terminal is dropped" do
    ["\e]11;rgb:1e1e/1e1e/1e1e\e\\", "\e]0;é\a", "\eP1+r544e\e\\", "\eXa\e\\", "\e^a\e\\", "\e_Gi=1;OK\e\\"].each do |reply|
      assert_equal ["a"], feed("#{reply}a"), reply.inspect
    end
  end

  test "an unfinished or broken string is keys at once" do
    assert_equal [:"alt_]"], feed("\e]")
    assert_equal %i[alt_P], feed("\eP")
    assert_equal [:"alt_]", "1", "1"], feed("\e]11")
    assert_equal [:alt_P, "a", :enter, :"alt_\\"], feed("\ePa\r\e\\")
    assert_equal [:alt_P, "a", :ctrl_g], feed("\ePa\a")
    assert_equal [:alt__, :up, :"alt_\\"], feed("\e_\e[A\e\\")
  end

  test "the numeric keypad in application mode types its characters" do
    assert_equal %w[0 1 2 3 4 5 6 7 8 9], feed(("p".."y").map { |final| "\eO#{final}" }.join)
    assert_equal ["*", "+", ",", "-", ".", "/", "="], feed("\eOj\eOk\eOl\eOm\eOn\eOo\eOX")
  end

  test "modifiers before a keypad final give no character" do
    assert_equal [:alt_O, "2", "p"], feed("\eO2p")
  end

  test "a late cursor position report is no f3" do
    assert_equal [], feed("\e[24;80R\e[2;1R")
    assert_equal %i[f3 f3 f3], feed("\e[R\e[1;5R\e[1;80R")
    assert_equal [:esc], feed("\e\e[24;80R")
  end

  test "an X10 mouse report is dropped with its three bytes" do
    assert_equal ["a"], feed("\e[M !!a")
    assert_equal ["a"], feed("\e[M\e\r\xFFa".b)
    assert_equal ["1"], feed("\e[1M1")
    assert_equal [:esc], feed("\e\e[M !!")
  end

  test "an X10 mouse report may arrive in pieces, and flush drops an unfinished one" do
    ["\e[M", " ", "!"].each do |part|
      assert_equal [], feed(part)
      assert_true keys.pending_escape?
    end
    assert_equal ["a"], feed("!a")
    feed("\e[M ")
    assert_equal [], keys.flush
    assert_equal ["a"], feed("a")
  end

  test "an overlong sequence split over feeds types none of its tail" do
    assert_equal [], feed("\e[#{"1;" * 20}")
    assert_true keys.pending_escape?
    assert_equal ["z"], feed("1;2mz")
    feed("\e[#{"1;" * 20}")
    assert_equal [], keys.flush
    assert_equal ["a"], feed("a")
  end

  test "alt bracket is a key when another key follows in the same read" do
    assert_equal [:"alt_[", :enter], feed("\e[\r")
    assert_equal [:"alt_[", "é"], feed("\e[é")
    assert_equal [:"alt_[", :up], feed("\e[\e[A")
    assert_equal [:esc, :"alt_[", :enter], feed("\e\e[\r")
  end

  test "the keypad's tab in application mode is tab" do
    assert_equal %i[tab tab], feed("\eOI\e\eOI")
  end

  test "st's delete key, a CSI P without parameters, is delete and not f1" do
    assert_equal %i[delete delete f1 f1], feed("\e[P\e\e[P\e[1;2P\eOP")
  end

  test "st's insert key is insert, and other h finals are ignored" do
    assert_equal %i[insert insert], feed("\e[4h\e\e[4h")
    assert_equal ["a"], feed("\e[h\e[2h\e[?4h\e[4;1ha")
  end
end
