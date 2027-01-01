# frozen_string_literal: true

require "test_helper"

class KeysTest < Test::Unit::TestCase
  def keys = @keys ||= Kudamono::Keys.new

  def feed(bytes) = keys.feed(bytes)

  def plain(keys) = keys.map { |key| Kudamono::Keys.plain(key) || key }

  def assert_keys(names, plain_names, bytes)
    keys = feed(bytes)
    assert_equal names, keys, bytes.inspect
    assert_equal plain_names, plain(keys), bytes.inspect
  end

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
    assert_keys %i[shift_f1], %i[f1], "\e[1;2P"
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

  test "modifiers on special keys are part of their names" do
    assert_keys %i[ctrl_up shift_delete], %i[up delete], "\e[1;5A\e[3;2~"
  end

  test "modified special keys are named with alt, ctrl and shift in that order" do
    assert_equal %i[shift_up ctrl_left alt_down ctrl_shift_end alt_shift_f3 alt_ctrl_shift_delete],
                 feed("\e[1;2A\e[1;5D\e[1;3B\e[1;6F\e[1;4R\e[3;8~")
    assert_equal %i[ctrl_page_up shift_f5 alt_insert ctrl_home shift_f1],
                 feed("\e[5;5~\e[15;2~\e[2;3~\e[1;5H\e[1;2P")
  end

  test "lock keys, super, hyper and meta do not count for special keys" do
    assert_equal %i[up up delete shift_up], feed("\e[1;65A\e[1;9A\e[3;129~\e[1;66A")
  end

  test "plain is the key that a key with modifiers falls back to" do
    { shift_up: :up, ctrl_shift_left: :left, alt_up: :up, shift_enter: :enter, ctrl_enter: :enter,
      alt_shift_enter: :alt_enter, alt_ctrl_enter: :alt_enter, ctrl_shift_tab: :shift_tab,
      alt_shift_tab: :shift_tab, ctrl_tab: :tab, alt_ctrl_tab: :alt_tab, alt_esc: :esc, ctrl_backspace: :backspace,
      alt_ctrl_shift_f12: :f12 }.each do |key, plain|
      assert_equal plain, Kudamono::Keys.plain(key), key.inspect
    end
  end

  # Without modifiers only Alt changed the name of Enter, Tab and Backspace, and only
  # Shift that of Tab, so that is what a new name has to fall back to.
  test "every encoding with modifiers falls back to the key it was before" do
    encodings = {
      up: ["\e[1;%dA", "\eO%dA"], f1: ["\e[1;%dP", "\eO1;%dP", "\e[11;%d~"], delete: ["\e[3;%d~"],
      enter: ["\e[13;%du", "\e[27;%d;13~", "\eO%dM"], tab: ["\e[9;%du", "\e[27;%d;9~"],
      backspace: ["\e[127;%du", "\e[27;%d;127~"], esc: ["\e[27;%du", "\e[27;%d;27~"]
    }
    encodings.each do |key, forms|
      forms.product((1..16).to_a).each do |form, modifiers|
        held = modifiers - 1
        old = if key == :tab && held.anybits?(1) then :shift_tab
              elsif held.anybits?(2) && %i[enter tab backspace].include?(key) then :"alt_#{key}"
              else key
              end
        now, = feed(format(form, modifiers))
        assert_equal old, Kudamono::Keys.plain(now) || now, format(form, modifiers).inspect
        assert_true Kudamono::Keys.name?(now), now.inspect
      end
    end
  end

  test "keys without modifiers, and those that had a name before, have no plain key" do
    [:up, :enter, :tab, :f1, :alt_enter, :shift_tab, :alt_tab, :alt_backspace, :alt_ctrl_x, :alt_ctrl_h,
     :alt_space, :ctrl_space, :ctrl_a, :alt_a, "a", " "].each do |key|
      assert_nil Kudamono::Keys.plain(key), key.inspect
    end
  end

  test "sequences split across feeds" do
    assert_equal [], feed("\e")
    assert_equal [], feed("[")
    assert_equal [], feed("5")
    assert_equal [:page_up], feed("~")
  end

  def mouse(action, x, y) = Kudamono::Keys::Mouse.new(action, x, y)

  test "an SGR left press is a click, with the column and row from 0" do
    assert_equal [mouse(:click, 0, 0), mouse(:click, 79, 23)], feed("\e[<0;1;1M\e[<0;80;24M")
  end

  test "the wheel goes up and down, whatever is held with it" do
    assert_equal [mouse(:up, 1, 2), mouse(:down, 1, 2)], feed("\e[<64;2;3M\e[<65;2;3M")
    assert_equal [mouse(:up, 0, 0), mouse(:down, 0, 0)], feed("\e[<68;1;1M\e[<93;1;1M")
  end

  test "a left press with a modifier is a click too" do
    assert_equal [mouse(:click, 0, 0)] * 3, feed("\e[<4;1;1M\e[<8;1;1M\e[<16;1;1M")
  end

  test "a press of the right or middle button is a click of its own, whatever is held" do
    assert_equal [mouse(:right_click, 1, 2), mouse(:middle_click, 1, 2)], feed("\e[<2;2;3M\e[<1;2;3M")
    assert_equal [mouse(:right_click, 0, 0), mouse(:middle_click, 0, 0)], feed("\e[<18;1;1M\e[<5;1;1M")
  end

  test "motion with the left button is a drag and without a button a move, whatever is held" do
    assert_equal [mouse(:drag, 4, 1), mouse(:move, 0, 0)], feed("\e[<32;5;2M\e[<35;1;1M")
    assert_equal [mouse(:drag, 0, 0)] * 3, feed("\e[<36;1;1M\e[<40;1;1M\e[<48;1;1M")
    assert_equal [mouse(:move, 0, 0)] * 3, feed("\e[<39;1;1M\e[<43;1;1M\e[<51;1;1M")
  end

  test "a sideways wheel is :left or :right" do
    assert_equal [mouse(:left, 1, 2), mouse(:right, 1, 2)], feed("\e[<66;2;3M\e[<67;2;3M")
  end

  test "releases, other buttons and their motion give no key" do
    reports = %w[<0;1;1m <64;1;1m <1;1;1m <2;1;1m <3;1;1M <32;1;1m <35;1;1m <33;1;1M <34;1;1M
                 <98;1;1M <96;1;1M <128;1;1M]
    assert_equal ["a"], feed("#{reports.map { |report| "\e[#{report}" }.join}a")
  end

  test "a malformed mouse report or one far outside any screen gives no key" do
    reports = %w[<0;0;1M <0;1;0M <0;99999;1M <0;1;99999M <0;1M <0;1;1;1M <;1;1M <0:0;1;1M <M <0;-1;1M
                 <0;1;1~]
    assert_equal ["a"], feed("#{reports.map { |report| "\e[#{report}" }.join}a")
  end

  test "a mouse report may arrive in pieces and with the 8-bit introducer" do
    assert_equal [], feed("\e[<0;1")
    assert_equal [mouse(:click, 11, 0)], feed("2;1M")
    assert_equal [mouse(:click, 0, 0), mouse(:click, 0, 0)], feed("\x9B<0;1;1M\xC2\x9B<0;1;1M".b)
  end

  test "a mouse report in a paste is text" do
    assert_equal [Kudamono::Keys::Paste.new("\e[<0;1;1M")], feed("\e[200~\e[<0;1;1M\e[201~")
  end

  test "unknown sequences are consumed silently" do
    assert_equal ["a"], feed("\e[99~\e[?1;2c\e[<3;1;1M\eOza")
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

  test "alt with a character of several code points is one key" do
    assert_equal [:"alt_\u00E9"], feed("\ee\u0301")
    assert_equal %i[alt_👍🏽 alt_🇧🇷], feed("\e👍🏽\e🇧🇷")
  end

  test "alt takes no more than its own character" do
    assert_equal [:alt_a, "b", :alt_a, "é", :alt_space, "\u0301", :alt_tab, "\u0301"],
                 feed("\eab\eaé\e \u0301\e\t\u0301")
  end

  test "endless accents are not joined to an alt key for ever" do
    first, *rest = feed("\ex#{"\u0301" * 200}")
    assert_operator first.name.bytesize, :<, 140
    assert_false rest.empty?
  end

  test "the name of alt with a character of several code points is one the parser gives" do
    assert_true Kudamono::Keys.name?(:alt_👍🏽)
    assert_false Kudamono::Keys.name?(:alt_ab)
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

  test "a paste start marker cut by a pause is still one" do
    ["\e[20", "\e[200", "\x9B20", "\x9B200"].each do |start|
      feed(start)
      assert_equal [], keys.flush, start.inspect
      assert_equal [], keys.flush, start.inspect
      rest = "\e[200~".byteslice((start.getbyte(0) == 0x1B ? start.bytesize : start.bytesize + 1)..)
      assert_equal [paste("rm x\n")], feed("#{rest}rm x\n\e[201~"), start.inspect
    end
  end

  test "a paste start marker can be cut by more than one pause" do
    feed("\e[20")
    keys.flush
    assert_equal [], feed("0")
    assert_equal [], keys.flush
    assert_equal [paste("a")], feed("~a\e[201~")
  end

  test "the next key works after half a paste start marker that nothing went on" do
    { "a" => ["a"], "~" => ["~"], "\e[A" => [:up], "\x03" => [:ctrl_c] }.each do |bytes, expected|
      feed("\e[20")
      keys.flush
      assert_equal expected, feed(bytes), bytes.inspect
    end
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

  test "modifiers on SS3 keys are part of their names" do
    assert_keys %i[shift_f1 ctrl_up ctrl_f4 alt_shift_f2], %i[f1 up f4 f2], "\eO2P\eO5A\eO1;5S\eO12Q"
    assert_equal [:alt_O, "2", "z"], feed("\eO2z")
    assert_equal [:alt_O, "1", "2", "3", "P"], feed("\eO123P")
    assert_equal [:alt_O, "2"], feed("\eO2")
  end

  test "an escape before a special key is alt" do
    assert_keys %i[alt_up alt_up alt_delete alt_shift_tab alt_up alt_f1], %i[up up delete shift_tab up f1],
                "\e\e[A\e\eOA\e\e[3~\e\e[Z\e\e[1;3A\e\eO3P"
    assert_false keys.pending_escape?
  end

  test "an escape before anything else is still a key" do
    assert_equal [:esc, :"alt_["], feed("\e\e[") + keys.flush
    assert_equal [:esc], feed("\e\e[1;")
    assert_keys %i[alt_up], %i[up], "3A"
    assert_equal [:esc, paste("x")], feed("\e\e[200~x\e[201~")
    assert_equal [:esc, :alt_a], feed("\e\ea")
    assert_equal [:esc], feed("\e\e[99~")
  end

  test "the final byte of an overlong sequence goes with it" do
    assert_equal ["z"], feed("\e[#{"1;" * 20}mz")
    assert_equal ["z"], feed("\e[#{"1;" * 20}\rz").last(1)
  end

  test "an escape before a Linux console function key is alt" do
    assert_keys %i[alt_f1 alt_f5], %i[f1 f5], "\e\e[[A\e\e[[E"
  end

  test "rxvt shifted arrows are shifted arrows" do
    assert_keys %i[shift_up shift_down shift_right shift_left alt_shift_up alt_shift_left],
                %i[up down right left up left], "\e[a\e[b\e[c\e[d\e\e[a\e\e[d"
  end

  test "rxvt control arrows are control arrows" do
    assert_keys %i[ctrl_up ctrl_down ctrl_right ctrl_left alt_ctrl_up alt_ctrl_left],
                %i[up down right left up left], "\eOa\eOb\eOc\eOd\e\eOa\e\eOd"
  end

  test "rxvt modified editing keys end in a dollar, caret or at sign" do
    assert_keys [:shift_delete, "a", "b"], [:delete, "a", "b"], "\e[3$ab"
    assert_keys %i[ctrl_delete ctrl_shift_home shift_insert alt_shift_delete], %i[delete home insert delete],
                "\e[3^\e[7@\e[2$\e\e[3$"
  end

  test "a dollar after anything but one known number is part of a longer sequence" do
    assert_equal ["a"], feed("\e[?2026;2$y\e[4;2$y\e[99$y\e[3;5^\e[99@a")
  end

  test "xterm modifyOtherKeys sequences are the keys they stand for" do
    assert_keys %i[ctrl_enter ctrl_tab ctrl_esc ctrl_backspace ctrl_backspace ctrl_space],
                %i[enter tab esc backspace backspace ctrl_space],
                [13, 9, 27, 127, 8, 32].map { |code| "\e[27;5;#{code}~" }.join
    assert_keys %i[shift_enter alt_enter shift_tab], %i[enter alt_enter shift_tab],
                "\e[27;2;13~\e[27;3;13~\e[27;2;9~"
    assert_keys %i[alt_tab alt_esc alt_space alt_backspace], %i[alt_tab esc alt_space alt_backspace],
                "\e[27;3;9~\e[27;3;27~\e[27;3;32~\e[27;3;127~"
    assert_equal [:ctrl_c, "a"], feed("\e[27;5;99~\e[27;5~\e[27~a")
  end

  test "CSI u sequences are the keys they stand for" do
    assert_keys [:shift_enter, :ctrl_tab, :ctrl_backspace, " ", :shift_tab],
                [:enter, :tab, :backspace, " ", :shift_tab], "\e[13;2u\e[9;5u\e[127;5u\e[32;2u\e[9;2u"
    assert_equal %i[enter esc alt_enter], feed("\e[13u\e[27u\e[13;3u")
    assert_equal [:ctrl_c, "a"], feed("\e[99;5u\e[u\e[?1u\e[13;2:3u\e[13;2;1ua")
  end

  test "a whole OSC, DCS, SOS, PM or APC string from the terminal is dropped" do
    ["\e]10;rgb:1e1e/1e1e/1e1e\e\\", "\e]0;é\a", "\eP1+r544e\e\\", "\eXa\e\\", "\e^a\e\\", "\e_Gi=1;OK\e\\"].each do |reply|
      assert_equal ["a"], feed("#{reply}a"), reply.inspect
    end
  end

  def background(light) = Kudamono::Keys::Background.new(light: light)

  test "an answer about the background colour says whether it is light" do
    { "\e]11;rgb:ffff/ffff/ffff\e\\" => true, "\e]11;rgb:0000/0000/0000\a" => false,
      "\e]11;rgb:f/f/f\a" => true, "\e]11;rgb:1e/1e/1e\a" => false, "\e]11;rgba:fff/fff/fff/000\a" => true,
      "\x9D11;rgb:ffff/ffff/ffff\x9C".b => true, "\u009D11;rgb:0000/0000/0000\a" => false }.each do |reply, light|
      assert_equal [background(light), "a"], feed(reply.b + "a"), reply.inspect
    end
  end

  test "light is more than half of the perceived luminance" do
    { "0000/ffff/0000" => true, "ffff/0000/ffff" => false, "8000/8000/8000" => true,
      "7fff/7fff/7fff" => false }.each do |rgb, light|
      assert_equal [background(light)], feed("\e]11;rgb:#{rgb}\a"), rgb
    end
  end

  test "an answer split over reads is one event, and a garbled one is dropped" do
    assert_equal [], feed("\e]11;rgb:ffff/ff")
    assert_equal [background(true)], feed("ff/ffff\e\\")
    ["rgb:zz/00/00", "rgb:00/00", "rgb:00000/0/0", "#ffffff", "?"].each do |colour|
      assert_equal ["a"], feed("\e]11;#{colour}\aa"), colour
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
    assert_keys %i[f3 ctrl_f3 alt_ctrl_shift_f3], %i[f3 f3 f3], "\e[R\e[1;5R\e[1;80R"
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

  test "the keypad's tab in application mode is tab, and alt tab after an escape" do
    assert_equal %i[tab alt_tab], feed("\eOI\e\eOI")
  end

  test "st's delete key, a CSI P without parameters, is delete and not f1" do
    assert_keys %i[delete alt_delete shift_f1 f1], %i[delete delete f1 f1], "\e[P\e\e[P\e[1;2P\eOP"
  end

  test "st's insert key is insert, and other h finals are ignored" do
    assert_keys %i[insert alt_insert], %i[insert insert], "\e[4h\e\e[4h"
    assert_equal ["a"], feed("\e[h\e[2h\e[?4h\e[4;1ha")
  end

  # The same key in the CSI u and the modifyOtherKeys form.

  def both(code, modifiers) = feed("\e[#{code};#{modifiers}u\e[27;#{modifiers};#{code}~")

  test "control with a letter is what the control byte is, in both forms" do
    { 97 => :ctrl_a, 99 => :ctrl_c, 65 => :ctrl_a, 122 => :ctrl_z,
      105 => :tab, 106 => :enter, 109 => :enter, 104 => :backspace }.each do |code, key|
      assert_equal [key, key], both(code, 5), code.to_s
    end
    assert_equal %i[ctrl_a ctrl_a], both(97, 6)
    assert_equal %i[alt_ctrl_a alt_ctrl_a], both(97, 7)
    assert_equal [:alt_ctrl_a], feed("\e\x01")
  end

  test "control with a symbol is what the control byte is, and others are ignored" do
    { 91 => :esc, 92 => :ctrl_backslash, 93 => :ctrl_right_bracket, 94 => :ctrl_caret,
      95 => :ctrl_underscore, 47 => :ctrl_underscore, 64 => :ctrl_space }.each do |code, key|
      assert_equal [key, key], both(code, 5), code.to_s
    end
    [48, 57, 59, 96, 123, 233].each { |code| assert_equal [], both(code, 5), code.to_s }
  end

  test "control with a question mark is backspace, as its control byte is, in every form by number" do
    assert_equal %i[backspace backspace], both(63, 5)
    assert_equal %i[backspace backspace], both(63, 6)
    assert_equal %i[alt_backspace alt_backspace], both(63, 7)
  end

  test "control with space is ctrl space, and shift with space is a space" do
    assert_equal %i[ctrl_space ctrl_space], both(32, 5)
    assert_equal %i[alt_ctrl_space alt_ctrl_space], both(32, 7)
    assert_equal [" ", " "], both(32, 2)
  end

  test "alt with a character is alt and the character" do
    assert_equal %i[alt_a alt_a], both(97, 3)
    assert_equal %i[alt_A alt_A], both(65, 4)
    assert_equal %i[alt_A alt_A], both(97, 4)
    assert_equal %i[alt_é alt_é], both(233, 3)
    assert_equal %i[alt_! alt_!], both(33, 3)
  end

  test "plain and shifted characters are typed" do
    assert_equal ["a", "a"], both(97, 1)
    assert_equal ["a"], feed("\e[97u")
    assert_equal ["A", "A"], both(97, 2)
    assert_equal ["A", "A"], both(65, 2)
    assert_equal ["!", "!"], both(33, 2)
    assert_equal ["é", "~", "ß"], feed("\e[233u\e[126u\e[223;2u")
  end

  test "codes that are no printable character are ignored" do
    [0, 1, 31, 128, 159, 0xD800, 0xDFFF, 0xE000, 0xF8FF, 0x110000, 10**20].each do |code|
      [1, 2, 3, 5].each { |modifiers| assert_equal [], both(code, modifiers), "#{code};#{modifiers}" }
    end
    assert_equal ["\u00A0", "\uF900", "\u{10FFFF}"], feed("\e[160u\e[63744u\e[1114111u")
  end

  test "a character with super, hyper or meta types nothing, and lock keys do not count" do
    [9, 17, 33, 13].each do |modifiers|
      [97, 32].each { |code| assert_equal [], both(code, modifiers), "#{code};#{modifiers}" }
    end
    assert_equal ["a", "a"], both(97, 65)
    assert_equal ["a", "a"], both(97, 129)
    assert_equal [:ctrl_a, :ctrl_a], both(97, 197)
  end

  test "the kitty keypad types its characters and moves like the other keys" do
    typed = (57399..57416).map { |code| "\e[#{code}u" }.join
    assert_equal [*"0".."9", ".", "/", "*", "-", "+", :enter, "=", ","], feed(typed)
    moves = (57417..57426).map { |code| "\e[#{code}u" }.join
    assert_equal %i[left right up down page_up page_down home end insert delete], feed(moves)
    assert_keys %i[alt_1 alt_enter ctrl_up], %i[alt_1 alt_enter up], "\e[57400;3u\e[57414;3u\e[57419;5u"
    assert_equal [], feed("\e[57400;9u\e[57427u\e[27;1;57400~")
  end

  test "a pressed or repeated key is the key, and a released one is nothing" do
    assert_equal %i[up up delete delete], feed("\e[1;1:1A\e[1;1:2A\e[3;1:1~\e[3;1:2~")
    assert_equal ["a", "a", :ctrl_a], feed("\e[97;1:1u\e[97;1:2u\e[97;5:2u")
    assert_equal [], feed("\e[1;1:3A\e[3;1:3~\e[97;1:3u\e[13;2:3u\e[1;5:3P")
  end

  test "letters reported with alternate keys are as typed" do
    assert_equal [:ctrl_a, :alt_A], feed("\e[97::113;5u\e[97:65;4u")
  end

  test "of alternate codes the shifted one counts with shift, and else the first" do
    assert_equal ["!"], feed("\e[49:33;2u")
    assert_equal ["1", "a", "A"], feed("\e[49:33u\e[97:65u\e[97::97;2u")
    assert_equal [:ctrl_a, :ctrl_c], feed("\e[97:65;5u\e[99::99;5u")
    assert_equal ["a"], feed("\e[97:65;2;1ua\e[1:2A\e[3:1~")
  end

  test "a late reply split over two reads is dropped whole" do
    ["\e]10;rgb:0000/0000/0000\e\\", "\e]0;é\a", "\eP1+r544e\e\\", "\eP>|kitty 0.3\e\\", "\eP1$r0m\e\\",
     "\eP!|00\e\\", "\e_Gi=1;OK\e\\"].each do |reply|
      bytes = reply.b
      from = reply.start_with?("\e]") ? reply.index(";") + 1 : reply.index(/[+$>!|G]/) + 1
      (from...bytes.bytesize).each do |at|
        assert_equal [], feed(bytes.byteslice(0, at)), "#{reply.inspect} cut at #{at}"
        assert_true keys.pending_escape?
        assert_equal ["a"], feed(bytes.byteslice(at..) + "a"), "#{reply.inspect} cut at #{at}"
      end
    end
  end

  test "flush drops an unfinished reply whole" do
    ["\e]11;rgb:0000/", "\e]11;a\e", "\eP1+r54", "\eP>|k", "\e_Gi=1;"].each do |start|
      assert_equal [], feed(start)
      assert_equal [], keys.flush, start.inspect
      assert_equal ["a"], feed("a")
    end
  end

  test "a control character or too great a length makes an unfinished reply keys" do
    assert_equal [], feed("\e]11;a")
    assert_equal [:"alt_]", "1", "1", ";", "a", :enter], feed("\r")
    assert_equal [:alt_P, "+", "q", :up], feed("\eP+q\e[A")
    assert_equal 0, feed("\e]1;#{"x" * 4000}").size
    assert_equal [:"alt_]", "1", ";", "x"], feed("x" * 100).first(4)
    assert_equal ["a"], feed("a")
  end

  test "control with the digits 2 to 8 and tilde is the control byte terminals send" do
    { 50 => :ctrl_space, 51 => :esc, 52 => :ctrl_backslash, 53 => :ctrl_right_bracket, 54 => :ctrl_caret,
      55 => :ctrl_underscore, 56 => :backspace, 126 => :ctrl_caret }.each do |code, key|
      assert_equal [key, key], both(code, 5), code.to_s
    end
    assert_equal %i[ctrl_caret ctrl_space], feed("\e[54;6u\e[50;6u")
    assert_equal %i[alt_ctrl_space alt_backspace], feed("\e[50;7u\e[56;7u")
  end

  test "control with shift and minus is ctrl underscore, and control with minus is not" do
    assert_equal %i[ctrl_underscore ctrl_underscore], both(45, 6)
    assert_equal [], both(45, 5)
  end

  test "the text the kitty protocol adds to a key is what was typed" do
    assert_equal ["a", "A", "a", "!"], feed("\e[97;;97u\e[97;2;65u\e[97;1:1;97u\e[49;2;33u")
    assert_equal ["a"], feed("\e[97;65;97u")
    assert_equal %i[ctrl_a alt_a], feed("\e[97;5;97u\e[97;3;97u")
    assert_equal [], feed("\e[97;9;97u\e[97;1:3;97u")
    assert_equal [], feed("\e[13;;13u\e[97;;97:127u\e[97;;159u\e[97;;55296u\e[97;;#{10**20}u")
  end

  test "a text event without a key is its text" do
    assert_equal ["å", "åä", " "], feed("\e[0;;229u\e[0;;229:228u\e[0;;32u")
    assert_equal [], feed("\e[0u\e[0;;u")
  end

  test "an escape before a keypad key in application mode is alt and its character" do
    assert_equal %i[alt_0 alt_9 alt_* alt_=], feed("\e\eOp\e\eOy\e\eOj\e\eOX")
    assert_false keys.pending_escape?
    assert_equal [:esc], feed("\e\eO")
    assert_equal ["0"], feed("p")
  end

  test "control with a key of another layout is control with its base layout letter" do
    assert_equal [:ctrl_c], feed("\e[1089::99;5u")
    assert_equal %i[ctrl_c ctrl_c alt_ctrl_c], feed("\e[1089:1057:99;5u\e[1089:1057:99;6u\e[1089::99;7u")
    assert_equal %i[ctrl_a ctrl_a], feed("\e[97::113;5u\e[97:65:113;6u")
    assert_equal [:alt_ф, "ф"], feed("\e[1092::97;3u\e[1092::97u")
    assert_keys %i[ctrl_enter], %i[enter], "\e[13::99;5u"
  end

  test "a sequence that never ends is dropped as it comes, and takes little time" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_equal [], feed("\e[")
    2000.times { assert_equal [], feed("1" * 100) }
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 0.5
    assert_equal ["z"], feed("mz")
  end

  test "an 8-bit CSI or SS3, as a byte or in UTF-8, starts a sequence like its 7-bit form" do
    assert_equal %i[up up f1 f1 delete], feed("\x9BA\xC2\x9BA\x8FP\xC2\x8FP\xC2\x9B3~".b)
    assert_equal ["⛔", paste("\u009BA\u008FP")], feed("⛔\e[200~\u009BA\u008FP\e[201~")
    ["\x9BA", "\u009BA", "\u008FA"].each do |key|
      bytes = key.b
      (1...bytes.bytesize).each do |at|
        assert_equal [], feed(bytes.byteslice(0, at))
        assert_equal [:up], feed(bytes.byteslice(at..)), "#{key.inspect} cut at #{at}"
      end
    end
  end

  test "an 8-bit introducer with nothing of a sequence after it types nothing" do
    ["\x9B", "\x8F", "\u009B", "\u008F"].each do |introducer|
      assert_equal [], feed(introducer)
      assert_true keys.pending_escape?
      assert_equal [], keys.flush, introducer.inspect
      assert_equal ["a", "c"], feed("a#{introducer.b}c".b)
      assert_equal [:enter], feed("#{introducer.b}\r".b)
    end
  end


  test "a long text event of the kitty protocol is its text" do
    assert_equal ["こんにちは世界"], feed("\e[0;;12371:12435:12395:12385:12399:19990:30028u")
    assert_equal [], feed("\e[0;;#{(["97"] * 2000).join(":")}u")
    assert_equal [], feed("\e[0;;#{(["97"] * 2000).join(":")}")
    assert_equal ["z"], feed(":97uz")
  end

  test "a paste between 8-bit markers ends" do
    ["\x9B".b, "\xC2\x9B".b].each do |introducer|
      bytes = "#{introducer}200~hi#{introducer}201~a".b
      assert_equal [paste("hi"), "a"], feed(bytes), introducer.inspect
      assert_equal [paste("x"), "a"], feed("#{introducer}200~x\e[201~a".b)
      (1...bytes.bytesize).each do |at|
        assert_equal [paste("hi"), "a"], feed(bytes.byteslice(0, at)) + feed(bytes.byteslice(at..)), "cut at #{at}"
      end
    end
    assert_equal [paste("ě201~")], feed("\e[200~ě201~\e[201~")
  end

  test "flush and continues_paste_end? know the 8-bit end marker" do
    ["\x9B".b, "\xC2\x9B".b].each do |introducer|
      feed("#{introducer}200~ab#{introducer}20".b)
      assert_true keys.continues_paste_end?("1~")
      assert_false keys.continues_paste_end?("x")
      assert_equal [paste("ab")], keys.flush, introducer.inspect
    end
    feed("\x9B200~ab".b)
    assert_true keys.continues_paste_end?("\x9B201~".b)
    assert_true keys.continues_paste_end?("\e[201~")
    keys.flush
    feed("\e[200~ab")
    assert_false keys.continues_paste_end?("\x9B".b)
  end

  def eight_bit_replies
    [["\x9D", "10;rgb:00/00/00"], ["\x9D", "0;title"], ["\x90", "1+r544e"], ["\x98", "a"], ["\x9E", "a"],
     ["\x9F", "Gi=1;OK"]].flat_map do |byte, body|
      [byte.b, "\xC2".b + byte.b].product(["\x9C".b, "\xC2\x9C".b, "\e\\".b]).map do |introducer, terminator|
        [introducer, body, terminator]
      end
    end
  end

  test "a late reply with 8-bit controls is dropped" do
    eight_bit_replies.each do |introducer, body, terminator|
      assert_equal ["a"], feed("#{introducer}#{body}#{terminator}a".b), [introducer, body, terminator].inspect
    end
    assert_equal ["a"], feed("\x9D11;x\aa".b)
  end

  test "a late 8-bit reply split over two reads is dropped whole, and flush drops an unfinished one" do
    ["\x9D11;rgb:00\x9C", "\xC2\x9D11;rgb:00\xC2\x9C", "\x901+r54\e\\", "\x9FGi=1;OK\x9C"].each do |reply|
      bytes = reply.b
      from = bytes.index(/[;+G]/n) + 1
      (from...bytes.bytesize).each do |at|
        assert_equal [], feed(bytes.byteslice(0, at)), "#{reply.inspect} cut at #{at}"
        assert_true keys.pending_escape?
        assert_equal ["a"], feed(bytes.byteslice(at..) + "a"), "#{reply.inspect} cut at #{at}"
      end
      feed(bytes.byteslice(0, from))
      assert_equal [], keys.flush, reply.inspect
      assert_equal ["a"], feed("a")
    end
  end

  test "a stray 8-bit byte with no reply after it is dropped at once" do
    ["\x9D", "\x90", "\xC2\x9D", "\x9F"].each do |byte|
      assert_equal ["a"], feed("#{byte.b}a".b)
      assert_equal [], feed(byte.b)
      assert_false keys.pending_escape?
    end
    assert_equal ["x"], feed("\x9D11;#{"x" * 4100}".b).last(1)
  end

  test "an escape before the keypad's enter in application mode is alt enter" do
    assert_equal %i[alt_enter alt_tab], feed("\e\eOM\e\eOI")
  end

  test "an SS3 enter with the alt modifier is alt enter" do
    assert_keys %i[alt_enter alt_enter shift_enter ctrl_enter], %i[alt_enter alt_enter enter enter],
                "\eO3M\eO1;3M\eO2M\eO5M"
  end

  test "st's shift home is home" do
    assert_equal [:home], feed("\e[2J")
    assert_equal ["a"], feed("\e[3J\e[?2Ja")
  end

  test "st's control and shift end are end" do
    assert_equal %i[end end], feed("\e[J\e[K")
    assert_equal ["a"], feed("\e[1K\e[2La")
  end

  test "st's shift and control insert are insert" do
    assert_equal %i[insert insert], feed("\e[4l\e[L")
    assert_equal ["a"], feed("\e[2l\e[la")
  end

  test "st's shift and control delete are delete" do
    assert_equal [:delete], feed("\e[2K")
    assert_equal [], feed("\e[M")
    assert_true keys.pending_escape?
    assert_equal [:delete], keys.flush
    assert_equal [], feed("\e[M ")
    assert_equal [], keys.flush
  end

  test "a character of several code points in one read is one key" do
    ["👍🏽", "🇧🇷", "❤️", "👨‍👩‍👧"].each { |char| assert_equal [char], feed(char), char }
    assert_equal ["🇧🇷", "🇧🇷"], feed("🇧🇷🇧🇷")
    assert_equal ["👍", "🏽"], feed("👍") + feed("🏽")
  end

  test "a letter and its combining accent in one read are the composed letter" do
    assert_equal ["é", "a"], feed("e\u0301a")
    assert_equal ["\uF900"], feed("\uF900")
  end

  test "long runs of 8-bit introducers or combining marks take little time" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ["\x9D".b, "\xC2\x90".b, "\u0301".b].each { |unit| Kudamono::Keys.new.feed(unit * 8000) }
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 0.5
  end

  test "alt stays with Ctrl and a character whose control byte is that of escape" do
    assert_equal %i[alt_esc alt_esc alt_esc], feed("\e[91;7u\e[27;7;91~\e[51;7u")
    assert_equal %i[esc esc esc], feed("\e[91;5u\e[27;5;91~\e[51;5u")
  end

  test "mintty's Ctrl+Tab, CSI 1 ; modifiers I, is Tab with those modifiers" do
    [false, true].each do |kitty|
      (2..8).each do |modifiers|
        mintty, csi_u = ["\e[1;#{modifiers}I", "\e[9;#{modifiers}u"].map do |sequence|
          Kudamono::Keys.new(kitty: kitty).feed(sequence)
        end
        assert_equal 1, csi_u.size, modifiers.to_s
        assert_equal csi_u, mintty, "#{modifiers} #{kitty}"
      end
    end
  end

  test "a bare CSI I or O says that the window has got or lost the focus" do
    [false, true].each do |kitty|
      parser = Kudamono::Keys.new(kitty: kitty)
      assert_equal [Kudamono::Keys::Window.new(true), Kudamono::Keys::Window.new(false)],
                   parser.feed("\e[I\e[O") + parser.flush
    end
  end

  test "CSI O with parameters is no window report" do
    assert_equal [], feed("\e[1;5O")
  end

  # What a terminal sends with flag 1 of the kitty protocol, and the bytes without it.
  KITTY_AND_LEGACY = [
    ["\e[27u", "\e"],
    *("a".."z").map { |letter| ["\e[#{letter.ord};5u", (letter.ord - 96).chr] },
    *("a".."z").map { |letter| ["\e[#{letter.ord};3u", "\e#{letter}"] },
    *("a".."z").map { |letter| ["\e[#{letter.ord};7u", "\e#{(letter.ord - 96).chr}"] },
    ["\e[97;4u", "\eA"], ["\e[99;6u", "\x03"],
    ["\e[32;5u", "\x00"], ["\e[47;5u", "\x1F"], ["\e[92;5u", "\x1C"], ["\e[93;5u", "\x1D"], ["\e[91;5u", "\e"],
    ["\e[32;3u", "\e "], ["\e[13;3u", "\e\r"], ["\e[127;3u", "\e\x7F"], ["\e[9;3u", "\e\t"],
    ["\e[9;2u", "\e[Z"], ["\e[9;4u", "\e\e[Z"], ["\e[13u", "\r"], ["\e[9u", "\t"], ["\e[127u", "\x7F"],
    ["\e[A", "\e[A"], ["\e[1;2B", "\e[1;2B"], ["\e[1;5C", "\e[1;5C"], ["\e[1;3D", "\e[1;3D"],
    ["\e[H", "\eOH"], ["\e[F", "\eOF"], ["\e[5~", "\e[5~"], ["\e[3;5~", "\e[3;5~"],
    ["\e[P", "\eOP"], ["\e[Q", "\eOQ"], ["\e[13~", "\eOR"], ["\e[S", "\eOS"], ["\e[15~", "\e[15~"],
    ["\e[24~", "\e[24~"], ["\e[1;5P", "\e[1;5P"], ["\e[13;2~", "\e[1;2R"], ["\e[1;3S", "\e[1;3S"]
  ].freeze

  # Caps Lock and Num Lock add 64 and 128 to the modifiers, which are sent as one more.
  def with_locks(sequence)
    found = /\A\e\[(\d*)(?:;(\d+))?([u~A-HP-S])\z/.match(sequence) or return []
    number, held, final = found.captures
    number = "1" if number.empty?
    [64, 128, 192].map { |lock| "\e[#{number};#{(held || 1).to_i + lock}#{final}" }
  end

  def kitty_keys(bytes)
    parser = Kudamono::Keys.new(kitty: true)
    parser.feed(bytes) + parser.flush
  end

  test "keys under the kitty protocol have the names of their legacy bytes, lock keys or not" do
    KITTY_AND_LEGACY.each do |kitty, legacy|
      parser = Kudamono::Keys.new
      expected = parser.feed(legacy) + parser.flush
      assert_equal 1, expected.size, legacy.inspect
      [kitty, *with_locks(kitty)].each { |sent| assert_equal expected, kitty_keys(sent), sent.inspect }
    end
  end

  # st, which sends this for Delete, is never asked for the protocol.
  test "a bare CSI P is F1 under the kitty protocol and Delete otherwise" do
    assert_equal [:f1], kitty_keys("\e[P")
    assert_equal [:delete], feed("\e[P")
  end

  test "Shift+Enter and Ctrl+Enter as tmux sends them with modifyOtherKeys, in either form" do
    assert_equal %i[shift_enter ctrl_enter], feed("\e[27;2;13~\e[27;5;13~")
    assert_equal %i[shift_enter ctrl_enter], feed("\e[13;2u\e[13;5u")
  end

  test "a report of the terminal's colour scheme says whether the background is light" do
    assert_equal [Kudamono::Keys::Background.new(false), Kudamono::Keys::Background.new(true)],
                 feed("\e[?997;1n\e[?997;2n")
    assert_equal [], feed("\e[?997;3n\e[?996;1n\e[0n")
  end
end
