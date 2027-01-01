# frozen_string_literal: true

require "app_helper"
require_relative "../../examples/counter"
require_relative "../../examples/todo"
require_relative "../../examples/dashboard"
require_relative "../../examples/signup"
require_relative "../../examples/output"
require_relative "../../examples/search"
require_relative "../../examples/picker"
require_relative "../../examples/files"
require_relative "../../examples/chart"
require_relative "../../examples/chat"
require_relative "../../examples/table"
require_relative "../../examples/steps"
require "stringio"
require "tmpdir"
require "rbconfig"

class ExamplesTest < AppTestCase
  test "counter counts up and down and quits" do
    screen = start(Counter, width: 30, height: 6)
    screen.press("+", :up, "+", "-", :down, "+")
    assert_equal 2, screen.state.count
    assert_include screen.to_s, "Counter"
    assert_match(/│ +2 +│/, screen.to_s)
    screen.press("q")
    assert_false screen.running?
  end

  test "counter works through its buttons" do
    screen = start(Counter, width: 30, height: 6)
    assert_include screen.to_s, "[ - ] [ + ] q to quit"
    screen.press(:tab, :enter, " ")
    assert_equal 2, screen.state.count
    screen.press(:shift_tab, :enter)
    assert_equal 1, screen.state.count
  end

  test "signup asks for both fields" do
    screen = start(Signup, width: 50, height: 12)
    screen.type("Ada")
    screen.press(:tab, :enter)
    assert_include screen.to_s, "Name and password are required"
    screen.type("  ")
    screen.press(:tab, :enter)
    assert_equal "Name and password are required", screen.state.message
  end

  test "signup welcomes and clears" do
    screen = start(Signup, width: 50, height: 12)
    screen.type("Ada")
    screen.press(:tab)
    screen.type("secret")
    assert_include screen.to_s, "••••••"
    assert_not_include screen.to_s, "secret"
    screen.press(:enter)
    assert_include screen.to_s, "Welcome, Ada!"
    screen.press(:tab, :tab, :enter)
    assert_equal ["", "", ""], [screen.state.name, screen.state.password, screen.state.message]
    screen.type("Bo")
    assert_equal "Bo", screen.state.name
    screen.press(:tab, :tab, :enter)
    assert_equal "Name and password are required", screen.state.message
  end

  test "signup submits with its button and quits with esc" do
    screen = start(Signup, width: 50, height: 12)
    screen.type("Ada")
    screen.press(:tab)
    screen.type("pw")
    screen.press(:tab, " ")
    assert_include screen.to_s, "Welcome, Ada!"
    assert_include screen.to_s, "tab: next  enter: press  esc: quit"
    screen.press(:esc)
    assert_false screen.running?
  end

  test "todo adds, selects and deletes items, and quits with esc" do
    screen = start(Todo, width: 40, height: 10)
    screen.type("Milk")
    screen.press(:enter)
    assert_equal ["Buy fruit", "Milk"], screen.state.items
    assert_equal "", screen.state.draft
    assert_include screen.to_s, "2 items"
    screen.press(:down, :ctrl_d)
    assert_equal ["Buy fruit"], screen.state.items
    assert_equal 0, screen.state.selected
    screen.press(:ctrl_d, :ctrl_d, :down, :up)
    assert_empty screen.state.items
    assert_equal 0, screen.state.selected
    screen.type("   ")
    screen.press(:enter)
    assert_empty screen.state.items
    screen.press(:esc)
    assert_false screen.running?
  end

  test "todo keeps the selected item in sight when they do not all fit" do
    screen = start(Todo, width: 40, height: 8)
    1.upto(12) do |n|
      screen.type("item#{n}")
      screen.press(:enter)
    end
    # Back from the item added last to the first.
    screen.press(*[:up] * 12)
    assert_include screen.to_s, "Buy fruit"
    assert_not_include screen.to_s, "item12"
    screen.press(*[:down] * 20)
    assert_equal 12, screen.state.selected
    assert_include screen.to_s, "item12"
    assert_not_include screen.to_s, "Buy fruit"
    screen.press(*[:up] * 12)
    assert_include screen.to_s, "Buy fruit"
  end

  test "dashboard shows percentages and a table of services" do
    screen = start(Dashboard, width: 60, height: 14)
    ["CPU", "Memory", "Services", "50%", "99%"].each { |word| assert_include screen.to_s, word }
    ["name      port  status", "web       80    up", "database  5432  up", "cache     6379  idle"].each do |row|
      assert_include screen.to_s, "│#{row}"
    end
  end

  test "dashboard updates on a timer" do
    screen = start(Dashboard, width: 60, height: 14)
    before = screen.to_s
    screen.advance(2)
    assert_not_equal before, screen.to_s
    assert_include screen.to_s, "Up 2s"
    assert_include screen.to_s, "q: quit"
    screen.press("q")
    assert_false screen.running?
  end

  test "output shows the lines posted to it" do
    screen = start(Output, width: 30, height: 6)
    screen.app.post { state.lines << "hello" << "world" }
    screen.deliver
    assert_match(/│hello +│\n│world +│/, screen.to_s)
    assert_include screen.to_s, "running · q to quit"
  end

  test "output shows a coloured line as its plain text" do
    screen = start(Output, width: 30, height: 6)
    screen.app.post { state.lines << "\e[32mok\e[0m done" }
    screen.deliver
    assert_match(/│ok done +│/, screen.to_s)
  end

  test "output takes a tab to the next column that is a multiple of 8" do
    screen = start(Output, width: 30, height: 10)
    lines = ["x\ty", "abcdefgh\te", "\u65E5\tf", "\e[31mab\e[0m\a\tg", "\t\th", "caf\xFF\ti"]
    lines.each { |line| screen.app.add(line) }
    screen.deliver
    ["x       y ", "abcdefgh        e ", "\u65E5      f ", "ab      g ", "#{" " * 16}h ", "caf\uFFFD    i "].each do |line|
      assert_include screen.to_s, "│#{line}"
    end
    assert_equal lines.map(&:b), screen.state.lines.map(&:b)
  end

  test "output shows the last lines that fit, also after a resize" do
    screen = start(Output, width: 30, height: 6)
    screen.app.post { state.lines.concat((1..9).map { |n| "line #{n}" }) }
    screen.deliver
    shown = -> { screen.to_s.scan(/line (\d)/).flatten.map(&:to_i) }
    assert_equal [7, 8, 9], shown.call
    screen.resize(30, 9)
    assert_equal [4, 5, 6, 7, 8, 9], shown.call
    screen.resize(30, 4)
    assert_equal [9], shown.call
    screen.resize(30, 2)
    assert_equal [], shown.call
  end

  test "output notes the size of a paste, and a q in it does not quit" do
    screen = start(Output, width: 30, height: 6)
    screen.paste("quit")
    assert_include screen.to_s, "pasted 4 characters"
    assert_true screen.running?
  end

  test "output quits with q or esc" do
    ["q", :esc].each do |key|
      screen = start(Output, width: 30, height: 6)
      screen.press(key)
      assert_false screen.running?
    end
  end

  test "output notes a command it cannot start" do
    screen = start(Output, width: 80, height: 6)
    screen.app.follow("kudamono-no-such-command")
    assert_equal "No such file or directory - kudamono-no-such-command", screen.state.note
  end

  test "output has nothing to stop before it follows a command" do
    screen = start(Output, width: 30, height: 6)
    assert_nothing_raised { screen.app.stop }
  end

  test "output keeps the newest line when the note is too long for one row" do
    screen = start(Output, width: 18, height: 6)
    screen.app.post { state.lines << "a" << "b" << "c" }
    screen.deliver
    assert_match(/│a +│\n│b +│\n│c +│/, screen.to_s)
  end

  test "search filters the fruit as you type and selects with up and down" do
    screen = start(Search, width: 60, height: 20)
    assert_include screen.to_s, "Banana"
    screen.press(:down, :down)
    assert_equal 2, screen.state.selected
    screen.type("ap")
    assert_equal ["Apple", "Apricot", "Grape"], screen.state.found
    assert_equal 0, screen.state.selected
    assert_not_include screen.to_s, "Banana"
    screen.press(*[:down] * 9)
    assert_equal 2, screen.state.selected
    screen.press(:up, :up, :up)
    assert_equal 0, screen.state.selected
  end

  test "search says which fruit was picked, and typing goes back to the query after" do
    screen = start(Search, width: 60, height: 20)
    screen.press(:down, :enter)
    assert_include screen.to_s, "You picked Apricot."
    assert_false screen.app.focused?(:query)
    screen.press(:down, :up, :up)
    assert_equal 1, screen.state.selected
    screen.press(:enter)
    assert_not_include screen.to_s, "You picked"
    screen.type("kiwi")
    assert_equal "kiwi", screen.state.query
    screen.press(:enter)
    assert_nil screen.state.picked
  end

  test "search closes the dialog with esc, and quits with a second one" do
    screen = start(Search, width: 60, height: 20)
    screen.press(:enter, :esc)
    assert_nil screen.state.picked
    assert_true screen.running?
    screen.type("pl")
    assert_equal "pl", screen.state.query
    screen.press(:esc)
    assert_false screen.running?
  end

  test "todo counts a single item in the singular" do
    screen = start(Todo, width: 40, height: 10)
    assert_match(/^1 item +up/, screen.to_s)
  end

  test "output notes a paste of one character in the singular" do
    screen = start(Output, width: 40, height: 6)
    screen.paste("q")
    assert_include screen.to_s, "pasted 1 character ·"
  end

  test "output keeps the newest line in sight when a line takes several rows" do
    screen = start(Output, width: 30, height: 6)
    screen.app.post { state.lines << "a\u2028b\u2028c" << "d" << "last" }
    screen.deliver
    assert_match(/│d +│\n│last +│/, screen.to_s)
    assert_include screen.to_s, "Output"
    assert_include screen.to_s, "running · q to quit"
  end

  test "output keeps only the newest thousand lines" do
    screen = start(Output, width: 30, height: 6)
    screen.app.post { 1.upto(1002) { |n| add "line #{n}" } }
    screen.deliver
    lines = screen.state.lines
    assert_equal [1000, "line 3", "line 1002"], [lines.size, lines.first, lines.last]
  end

  test "todo takes no item of only non-ASCII spaces" do
    screen = start(Todo, width: 40, height: 10)
    screen.type("\u3000\u00A0 ")
    screen.press(:enter)
    assert_equal ["Buy fruit"], screen.state.items
    assert_equal "", screen.state.draft
  end

  test "signup takes a name or password of only non-ASCII spaces as blank" do
    [["\u3000", "pw"], ["Ada", "\u00A0"]].each do |name, password|
      screen = start(Signup, width: 50, height: 12)
      screen.type(name)
      screen.press(:tab)
      screen.type(password)
      screen.press(:enter)
      assert_equal "Name and password are required", screen.state.message
    end
  end

  test "search ignores spaces around the query" do
    screen = start(Search, width: 60, height: 20)
    screen.type(" apple ")
    assert_equal ["Apple"], screen.state.found
    assert_equal " apple ", screen.state.query
  end

  test "search ignores Unicode spaces around the query" do
    screen = start(Search, width: 60, height: 20)
    screen.type("\u3000apple\u00A0")
    assert_equal ["Apple"], screen.state.found
  end

  test "output counts an emoji of several code points as one character" do
    screen = start(Output, width: 40, height: 6)
    screen.paste("\u{1F44D}\u{1F3FD}")
    assert_include screen.to_s, "pasted 1 character ·"
  end

  test "todo strips the spaces around an item" do
    screen = start(Todo, width: 40, height: 10)
    screen.type("\u3000 Buy  milk \u00A0")
    screen.press(:enter)
    assert_equal ["Buy fruit", "Buy  milk"], screen.state.items
  end

  test "signup greets the name without the spaces around it" do
    screen = start(Signup, width: 50, height: 12)
    screen.type(" Ada\u3000")
    screen.press(:tab)
    screen.type("pw")
    screen.press(:enter)
    assert_equal "Welcome, Ada!", screen.state.message
  end

  def rows(screen) = screen.to_s.split("\n", -1)

  test "search keeps its box in sight on a narrow terminal" do
    screen = start(Search, width: 10, height: 5)
    assert_include screen.to_s, "Type a"
    assert_match(/\Aup/, rows(screen).last)
  end

  test "todo keeps its bottom line to one row on a narrow terminal" do
    screen = start(Todo, width: 20, height: 8)
    assert_match(/\A╰/, rows(screen)[-2])
    assert_match(/\A1 item +up/, rows(screen).last)
  end

  test "signup keeps its help to one row on a narrow terminal" do
    screen = start(Signup, width: 20, height: 12)
    assert_match(/\Atab: next/, rows(screen)[-2])
    assert_equal "", rows(screen).last
  end

  test "dashboard keeps a percentage on one row in a narrow gauge" do
    screen = start(Dashboard, width: 10, height: 5)
    assert_match(/\A└/, rows(screen)[2])
  end

  def picker(*items, height: 16)
    screen = Kudamono::Testing.start(Picker, width: 30, height: height, inline: true)
    screen.app.offer(items) unless items.empty?
    screen.deliver
  end

  test "picker shows its list, the first selected, and counts it" do
    screen = picker
    assert_match(/Type to filter/, screen.to_s)
    assert_include screen.to_s, "\napple\n"
    assert_include screen.to_s, "12/12"
    assert screen.style_at("apple").reverse
    assert_false screen.style_at("banana").reverse
  end

  test "picker matches the query's characters in order, ignoring case and spaces" do
    screen = picker("Makefile", "lib/app.rb", "README.md", "a+b.[c]")
    screen.type("l a r")
    assert_equal ["lib/app.rb"], screen.state.found
    assert_include screen.to_s, "1/4"
    screen.press(:ctrl_u)
    screen.type("+[]")
    assert_equal ["a+b.[c]"], screen.state.found
    screen.press(:ctrl_u)
    screen.type("e")
    assert_equal ["Makefile", "README.md"], screen.state.found
  end

  test "picker's match wants every character in order, and minds case only for a query with a capital" do
    assert_nil Picker.match("ba", "abc")
    assert_equal [0, 2], Picker.match("ac", "abc").last
    assert_equal [0, 2], Picker.match("ac", "ABC").last
    assert_nil Picker.match("Ac", "abc")
    assert_equal [0, 2], Picker.match("Ac", "AbcD").last
    assert_equal [0, []], Picker.match("", "abc")
    assert_equal [0, []], Picker.match("  ", "abc")
  end

  test "picker's match wants every word, in any order" do
    assert_equal [0, 1, 4, 5], Picker.match("cd ab", "abxxcd").last
    assert_nil Picker.match("ab zz", "abxxcd")
  end

  test "picker's match prefers runs, starts of words, early places and shorter texts" do
    score = ->(query, text) { Picker.match(query, text).first }
    { "abc" => ["xxabcx", "xaxbxc"], "fb" => ["foo_bar", "fooxbar"], "b" => ["foo-b", "fooxb"],
      "m" => ["a/m", "amx"], "d" => ["read.d", "readxd"], "p" => ["wrapPer", "wrapper"],
      "x" => ["xaaaa", "aaaax"], "q" => ["qa", "qaaaaaaa"] }.each do |query, (better, worse)|
      assert_operator score.(query, better), :>, score.(query, worse), "#{query}: #{better} over #{worse}"
    end
    assert_equal [0, 7], Picker.match("fb", "fabric_bar").last
    assert_equal [4, 5], Picker.match("ab", "a_x_ab").last
  end

  test "picker sorts its lines by score, ties and no query in the order given" do
    screen = picker("xaxbx", "zz", "ab", "ab.", "yab", "ab")
    screen.type("ab")
    assert_equal ["ab", "ab", "ab.", "yab", "xaxbx"], screen.state.found
    screen.press(:ctrl_u)
    assert_equal ["xaxbx", "zz", "ab", "ab.", "yab", "ab"], screen.state.found
  end

  test "picker highlights what matched, and keeps the selected row apart" do
    screen = picker("lib/app.rb", "other/app.rb")
    screen.type("ar")
    look = ->(x, y) { screen.style_at(x, y).to_h.values_at(:bold, :fg, :reverse) }
    assert_equal [true, :cyan, true], look.(4, 1)
    assert_equal [false, nil, true], look.(5, 1)
    assert_equal [true, :cyan, true], look.(8, 1)
    assert_equal [true, :cyan, false], look.(6, 2)
    assert_equal [false, nil, false], look.(7, 2)
    screen.press(:ctrl_u)
    assert_equal [false, nil, true], look.(0, 1)
  end

  test "picker highlights a coloured, tabbed or decomposed line in its own places" do
    screen = picker("\e[31mred\e[0m\tcafe\u0301 x")
    screen.type("d \u00E9x")
    assert_equal [true, :red], screen.style_at(2, 1).to_h.values_at(:bold, :fg)
    assert_equal [false, :red], screen.style_at(1, 1).to_h.values_at(:bold, :fg)
    assert_equal [true, :cyan], screen.style_at(11, 1).to_h.values_at(:bold, :fg)
    assert_equal [true, :cyan], screen.style_at(13, 1).to_h.values_at(:bold, :fg)
    assert_equal [false, nil], screen.style_at(10, 1).to_h.values_at(:bold, :fg)
    assert_include screen.to_s, "red     cafe\u0301 x"
  end

  test "picker moves with up, down, ctrl+p and ctrl+n, and typing selects the first again" do
    screen = picker("one", "two", "three")
    screen.press(:down, :ctrl_n, :down, :down)
    assert_equal 2, screen.state.selected
    screen.press(:up, :ctrl_p, :ctrl_p)
    assert_equal 0, screen.state.selected
    screen.press(:down)
    screen.type("t")
    assert_equal 0, screen.state.selected
  end

  test "picker picks the selected item with enter and quits" do
    screen = picker("one", "two")
    screen.press(:down, :enter)
    assert_equal "two", screen.state.picked
    assert_false screen.running?
  end

  test "picker quits with esc without a pick, and enter on no match does nothing" do
    screen = picker("one")
    screen.type("zzz")
    screen.press(:enter, :down, :up)
    assert_true screen.running?
    assert_include screen.to_s, "0/1"
    screen.press(:esc)
    assert_nil screen.state.picked
    assert_false screen.running?
  end

  test "picker shows ten matches at most, and keeps the selected one in sight" do
    screen = picker(*(1..10_000).map { |n| "item #{n}" })
    assert_equal 12, rows(screen).size
    screen.press(*[:down] * 30)
    assert_include screen.to_s, "item 31"
    assert_not_include screen.to_s, "item 21\n"
    screen.type("9999")
    assert_equal ["item 9999"], screen.state.found
    assert_equal 3, rows(screen).size
  end

  test "picker reads lines from a pipe, whatever bytes they hold" do
    assert_equal ["a", "b\xFFc", "", "d"], Picker.lines(StringIO.new("a\r\nb\xFFc\n\nd".b))
    assert_equal [], Picker.lines(StringIO.new(""))
  end

  test "picker copes with nothing to pick from" do
    screen = picker
    screen.app.offer([])
    screen.deliver
    screen.type("a")
    screen.press(:down, :enter)
    assert_include screen.to_s, "0/0"
    assert_true screen.running?
  end

  # A folder with two folders, two files and a hidden one, browsed on 80x12.
  def browsing(height: 12)
    Dir.mktmpdir do |dir|
      dir = File.realpath(dir)
      Dir.mkdir(File.join(dir, "src"))
      Dir.mkdir(File.join(dir, "doc"))
      File.write(File.join(dir, "src", "main.rb"), "puts 1\n")
      File.write(File.join(dir, "b.txt"), (1..40).map { |n| "line #{n}\n" }.join)
      File.write(File.join(dir, "a.txt"), "alpha\n\tindented\n")
      File.write(File.join(dir, ".hidden"), "no")
      screen = Kudamono::Testing.start(Files, width: 80, height: height)
      screen.app.browse(dir)
      # One in the environment of the tests would be run instead of their $EDITOR.
      visual = ENV.delete("VISUAL")
      begin
        yield screen.deliver, dir
      ensure
        ENV["VISUAL"] = visual
      end
    end
  end

  # Moves the file pane's selection to the entry of that name.
  def select(screen, name)
    screen.press(:home, *[:down] * screen.state.entries.index(name))
  end

  test "files lists folders first, then files, without hidden ones" do
    browsing do |screen|
      assert_equal ["../", "doc/", "src/", "a.txt", "b.txt"], screen.state.entries
      assert screen.app.focused?(:files)
      assert screen.style_at("src/").bold
      assert_equal :blue, screen.style_at("src/").fg
      assert screen.style_at("../").reverse
    end
  end

  test "files shows the selected file with line numbers, and a folder's entries" do
    browsing do |screen|
      select(screen, "src/")
      assert_include screen.to_s, "main.rb"
      select(screen, "a.txt")
      assert_match(/1 alpha +│\n.*2     indented/, screen.to_s)
      assert screen.style_at("1 alpha").dim
    end
  end

  test "files opens folders with enter and goes back with left, to where it was" do
    browsing do |screen, dir|
      select(screen, "src/")
      screen.press(:enter)
      assert_equal File.join(dir, "src"), screen.state.folder
      assert_equal ["../", "main.rb"], screen.state.entries
      screen.press(:left)
      assert_equal dir, screen.state.folder
      assert_equal "src/", screen.state.entries[screen.state.selected]
      select(screen, "../")
      screen.press(:enter)
      assert_equal File.dirname(dir), screen.state.folder
      assert_equal "#{File.basename(dir)}/", screen.state.entries[screen.state.selected]
    end
  end

  test "files moves to the text with enter or tab, and moves its current line" do
    browsing do |screen|
      select(screen, "b.txt")
      screen.press(:enter)
      assert screen.app.focused?(:text)
      assert_equal :cyan, screen.style_at("b.txt ─").fg
      screen.press(:down, :down)
      assert_equal 2, screen.state.line
      screen.press(:page_down)
      assert_equal 11, screen.state.line
      screen.press(:end)
      assert_include screen.to_s, "40 line 40"
      assert_not_include screen.to_s, " 1 line 1 "
      screen.press(:page_up, :home, :up)
      assert_equal 0, screen.state.line
      screen.press(:tab, :down)
      assert screen.app.focused?(:files)
      assert_equal 0, screen.state.line
    end
  end

  test "files says why there is no text" do
    browsing do |screen, dir|
      { "bin" => "a\0b", "empty" => "" }.each { |name, data| File.binwrite(File.join(dir, name), data) }
      File.symlink("nowhere", File.join(dir, "broken"))
      File.mkfifo(File.join(dir, "pipe"))
      File.symlink("/dev/zero", File.join(dir, "zero"))
      screen.app.browse(dir)
      screen.deliver
      { "bin" => "binary file", "empty" => "empty file", "broken" => "cannot be read",
        "pipe" => "not a regular file", "zero" => "not a regular file" }.each do |name, note|
        select(screen, name)
        assert_include screen.to_s, note, name
        screen.press(:enter, :down, :tab)
      end
    end
  end

  test "files copes with what vanishes and with what it may not read" do
    omit "root may read everything" if Process.uid.zero?
    browsing do |screen, dir|
      File.delete(File.join(dir, "a.txt"))
      select(screen, "a.txt")
      assert_include screen.to_s, "cannot be read"
      File.chmod(0, File.join(dir, "doc"), File.join(dir, "b.txt"))
      select(screen, "b.txt")
      assert_include screen.to_s, "cannot be read"
      select(screen, "doc/")
      assert_include screen.to_s, "cannot be read"
      screen.press(:enter)
      assert_equal ["../"], screen.state.entries
      assert_equal "cannot open #{File.join(dir, "doc")}", screen.state.status
    ensure
      File.chmod(0o755, File.join(dir, "doc"))
    end
  end

  test "files reads no more than the first 256 KB, of whatever bytes" do
    browsing do |screen, dir|
      File.binwrite(File.join(dir, "big"), "#{"x" * 1023}\n" * 300 + "\xFF")
      screen.app.browse(dir)
      screen.deliver
      select(screen, "big")
      assert_equal 256, screen.state.lines.size
    end
  end

  test "files leaves out a character that is cut where it stops reading" do
    browsing do |screen, dir|
      { "é" => 131_071, "€" => 87_381, "🍎" => 65_535 }.each do |char, whole|
        File.write(File.join(dir, "big"), "x#{char * 200_000}")
        screen.app.browse(dir)
        screen.deliver
        select(screen, "big")
        assert_equal ["x#{char * whole}"], screen.state.lines, char
      end
    end
  end

  test "files shows bytes that are not valid UTF-8 where nothing was cut" do
    browsing do |screen, dir|
      File.binwrite(File.join(dir, "short"), "ab\xC3")
      File.binwrite(File.join(dir, "big"), "\xFF\n#{"x" * 300_000}")
      screen.app.browse(dir)
      screen.deliver
      select(screen, "short")
      assert_equal ["ab\uFFFD"], screen.state.lines
      select(screen, "big")
      assert_equal "\uFFFD", screen.state.lines.first
    end
  end

  test "files edits the file with $EDITOR and reads it again" do
    browsing do |screen, dir|
      editor = ENV.fetch("EDITOR", nil)
      ENV["EDITOR"] = "#{RbConfig.ruby} -e 'File.write(ARGV[0], %(edited))'"
      select(screen, "a.txt")
      screen.press("e")
      assert_equal "edited", File.read(File.join(dir, "a.txt"))
      assert_include screen.to_s, "1 edited"
      ENV["EDITOR"] = "no-such-editor"
      screen.press("e")
      assert_include screen.to_s, "cannot run no-such-editor"
    ensure
      ENV["EDITOR"] = editor
    end
  end

  # Presses "e" with an editor that runs the Ruby given, the file being ARGV[0].
  def edit_with(screen, code)
    editor = ENV.fetch("EDITOR", nil)
    ENV["EDITOR"] = "#{RbConfig.ruby} -e '#{code}'"
    screen.press("e")
  ensure
    ENV["EDITOR"] = editor
  end

  def selected_entry(screen) = screen.state.entries[screen.state.selected]

  test "files lists the folder again after the editor, keeping the entry, its line and the status" do
    browsing do |screen|
      select(screen, "b.txt")
      screen.press("y", :tab, :down, :down)
      # A file that goes before the edited one moves it down the list.
      edit_with(screen, "File.write(File.join(File.dirname(ARGV[0]), %(0.txt)), %(new))")
      assert_equal ["../", "doc/", "src/", "0.txt", "a.txt", "b.txt"], screen.state.entries
      assert_equal "b.txt", selected_entry(screen)
      assert_equal 2, screen.state.line
      assert_include screen.to_s, "copied "
      assert_include screen.to_s, "3 line 3"
      # The next move is one like any other.
      screen.press(:shift_tab, :up)
      assert_equal 0, screen.state.line
      assert_not_include screen.to_s, "copied "
    end
  end

  test "files selects the nearest entry when the editor has removed or renamed the file" do
    browsing do |screen|
      select(screen, "a.txt")
      screen.press("y", :tab, :down)
      edit_with(screen, "File.delete(ARGV[0])")
      assert_equal ["../", "doc/", "src/", "b.txt"], screen.state.entries
      assert_equal "b.txt", selected_entry(screen)
      assert_equal 0, screen.state.line
      assert_include screen.to_s, "1 line 1"
      assert_not_include screen.to_s, "copied "
      assert_not_include screen.to_s, "cannot be read"
      edit_with(screen, "File.rename(ARGV[0], File.join(File.dirname(ARGV[0]), %(0.txt)))")
      assert_equal "0.txt", selected_entry(screen)
      assert_include screen.to_s, "1 line 1"
    end
  end

  test "files copes with a folder that cannot be read after the editor" do
    browsing do |screen, dir|
      select(screen, "src/")
      screen.press(:enter)
      select(screen, "main.rb")
      edit_with(screen, "require %(fileutils); FileUtils.rm_r(File.dirname(ARGV[0]))")
      assert_equal ["../"], screen.state.entries
      assert_equal 0, screen.state.selected
      assert_include screen.to_s, "a.txt"
      assert_true screen.running?
    end
  end

  test "files copies the path of the selected entry and says so until it moves" do
    browsing do |screen, dir|
      select(screen, "a.txt")
      screen.press("y")
      assert_equal File.join(dir, "a.txt"), screen.copied
      assert_include screen.to_s, "copied "
      screen.press(:down)
      assert_not_include screen.to_s, "copied "
    end
  end

  # The file pane's rows as text, without the status line.
  def file_pane(screen) = rows(screen)[0...-1].map { |row| row[0, 26] }

  test "files selects the file that is clicked" do
    browsing do |screen|
      screen.click("a.txt")
      assert_equal "a.txt", screen.state.entries[screen.state.selected]
      assert screen.app.focused?(:files)
      # Row 0 is the border, and the other pane has the name as its title.
      assert screen.style_at(2, screen.state.selected + 1).reverse
      assert_include screen.to_s, "1 alpha"
    end
  end

  test "files does not move a long list when a file in sight is clicked" do
    browsing do |screen, dir|
      # With a dot, so that the folder's random name, the title of the pane, can't hold one.
      30.times { |n| File.write(File.join(dir, format("f%02d.rb", n)), "") }
      screen.app.browse(dir)
      screen.deliver
      select(screen, "f20.rb")
      assert_not_include screen.to_s, "a.txt"
      before = file_pane(screen)
      screen.click("f15.rb")
      assert_equal "f15.rb", screen.state.entries[screen.state.selected]
      assert_equal before, file_pane(screen)
      screen.press(:up)
      assert_equal before, file_pane(screen)
    end
  end

  test "files moves to the line of the text that is clicked" do
    browsing do |screen|
      select(screen, "b.txt")
      screen.click("line 5")
      assert screen.app.focused?(:text)
      assert_equal 4, screen.state.line
      assert screen.style_at("line 5").reverse
    end
  end

  test "files scrolls the text with the wheel and leaves the focus on the files" do
    browsing do |screen|
      select(screen, "b.txt")
      3.times { screen.scroll("line 3", :down) }
      assert_equal 3, screen.state.line
      screen.scroll("line 3", :up)
      assert_equal 2, screen.state.line
      assert screen.app.focused?(:files)
      assert_equal "b.txt", screen.state.entries[screen.state.selected]
    end
  end

  test "files quits with q or esc and keeps its status line on a narrow terminal" do
    ["q", :esc].each do |key|
      browsing do |screen|
        screen.resize(30, 8)
        assert_equal 8, rows(screen).size
        screen.press(key)
        assert_false screen.running?
      end
    end
  end

  test "files gives a message the room it needs, and the keys what is left" do
    screen = started_on("/nosuch/thing")
    [100, 60, 40].each do |width|
      screen.resize(width, 12)
      assert_match(/\Acannot open \/nosuch\/thing {2,}\S.*\z/, rows(screen).last, width)
      assert_equal width, Kudamono::Width.of(rows(screen).last), width
    end
    assert_match(/…\z/, rows(screen).last)
    screen.resize(20, 12)
    assert_match(/\Acannot.*…\S*thing\z/, rows(screen).last)
  end

  test "files says it cannot run an editor with an unmatched quote, and goes on" do
    browsing do |screen|
      editor = ENV.fetch("EDITOR", nil)
      ENV["EDITOR"] = "vim 'x"
      select(screen, "a.txt")
      screen.press("e")
      assert_include screen.to_s, "cannot run vim 'x"
      assert_true screen.running?
    ensure
      ENV["EDITOR"] = editor
    end
  end

  test "files lists the keys that work, and resizes its panes by dragging between them" do
    browsing do |screen|
      screen.resize(120, 12)
      assert_equal "tab: pane  enter: open  e: edit  y: copy  q: quit", rows(screen).last[/tab.*/]
      screen.press(:tab)
      assert_equal "tab: pane  e: edit  y: copy  q: quit", rows(screen).last[/tab.*/]
      assert_equal 30, rows(screen).first.index("╮") + 1
      screen.drag("⋮", [44, 5])
      assert_equal 44, rows(screen).first.index("╮") + 1
      screen.drag([10, 2], [20, 2])
      assert_equal 44, rows(screen).first.index("╮") + 1
      screen.drag("⋮", [0, 5])
      assert_equal 10, rows(screen).first.index("╮") + 1
    end
  end

  test "files keeps the divider on the screen when the terminal narrows, and the split for when it widens" do
    browsing do |screen|
      screen.resize(100, 12)
      screen.drag("⋮", [79, 5])
      assert_equal 79, rows(screen).first.index("╮") + 1
      screen.resize(50, 12)
      assert_equal 30, rows(screen).first.index("╮") + 1
      assert_include screen.to_s, "⋮"
      screen.resize(25, 12)
      assert_equal 10, rows(screen).first.index("╮") + 1
      screen.resize(100, 12)
      assert_equal 79, rows(screen).first.index("╮") + 1
    end
  end

  test "files cuts long names in the middle, and long lines at their end" do
    browsing do |screen, dir|
      name = "a-#{"very-" * 10}long.txt"
      File.write(File.join(dir, name), "#{"word " * 30}\n")
      screen.app.browse(dir)
      screen.deliver
      select(screen, name)
      assert_match(/│ a-very-[a-z-]*…[a-z-]*long\.txt│/, screen.to_s)
      assert_match(/1 word [word ]*…│/, screen.to_s)
    end
  end

  LINE_BREAKS = ["\n", "\v", "\f", "\r", "\u0085", "\u2028", "\u2029"].freeze

  test "files gives a name with a line break one row in both panes" do
    browsing do |screen, dir|
      Dir.mkdir(File.join(dir, "odd"))
      LINE_BREAKS.each_with_index { |char, i| File.write(File.join(dir, "odd", "n#{i}#{char}l.txt"), "") }
      screen.app.browse(dir)
      screen.deliver
      select(screen, "odd/")
      LINE_BREAKS.each_index { |i| assert_include screen.to_s, "n#{i} l.txt" }
      screen.press(:enter)
      LINE_BREAKS.each_index { |i| assert_match(/│ n#{i} l\.txt +│/, screen.to_s) }
    end
  end

  test "files keeps its status line to one row for a path with a line break" do
    browsing do |screen, dir|
      File.write(File.join(dir, "nl\nname.txt"), "inside\n")
      screen.app.browse(dir)
      screen.deliver
      select(screen, "nl\nname.txt")
      assert_match(/\A╰.*╯\z/, rows(screen)[-2])
      assert_include screen.to_s, "1 inside"
      screen.press("y")
      assert_equal File.join(dir, "nl\nname.txt"), screen.copied
      assert_match(/\A╰.*╯\z/, rows(screen)[-2])
      assert_match(/\Acopied /, rows(screen).last)
    end
  end

  test "files opens and edits an entry with a line break in its name" do
    browsing do |screen, dir|
      editor = ENV.fetch("EDITOR", nil)
      ENV["EDITOR"] = "#{RbConfig.ruby} -e 'File.write(ARGV[0], %(edited))'"
      Dir.mkdir(File.join(dir, "d\ne"))
      File.write(File.join(dir, "d\ne", "f\ng"), "old")
      screen.app.browse(dir)
      screen.deliver
      select(screen, "d\ne/")
      screen.press(:enter)
      select(screen, "f\ng")
      screen.press("e")
      assert_equal "edited", File.read(File.join(dir, "d\ne", "f\ng"))
    ensure
      ENV["EDITOR"] = editor
    end
  end

  test "files shows a name that is not valid UTF-8" do
    browsing do |screen|
      screen.app.state.entries = ["bad\xFF\nname"]
      screen.app.state.selected = 0
      screen.deliver
      assert_include screen.to_s, "bad\uFFFD name"
    end
  end

  # macOS refuses to create such a file, so the list is set as if there were one.
  test "files copes with enter, y and e on a name that is not valid UTF-8" do
    browsing do |screen, dir|
      screen.app.state.entries = ["../", "bad\xFF"]
      screen.deliver
      screen.press(:down, :enter)
      assert screen.app.focused?(:text)
      screen.press(:shift_tab, "y", "e")
      assert_equal File.join(dir, "bad\uFFFD"), screen.copied
      assert_true screen.running?
    end
  end

  test "files does nothing with enter when there are no entries" do
    browsing do |screen|
      screen.app.state.entries = []
      screen.deliver
      screen.press(:enter)
      assert_true screen.running?
    end
  end

  test "files gives a line of text with a line break in it one row" do
    browsing do |screen, dir|
      File.write(File.join(dir, "odd.txt"), "a\fb\vc\rd\u2028e\tz\r\nsecond\n")
      screen.app.browse(dir)
      screen.deliver
      select(screen, "odd.txt")
      assert_match(/1 a b c d e   z +│\n.*2 second +│/, screen.to_s)
      screen.press(:enter)
      assert screen.style_at("a b c d e").reverse
    end
  end

  test "picker matches only what is seen of a line with sequences or overstrikes" do
    links = %w[apple pear].map { |name| "\e]8;;file:///home/zed/#{name}\e\\#{name}\e]8;;\e\\" }
    screen = picker(*links)
    screen.type("zed")
    assert_equal [], screen.state.found
    screen.press(:ctrl_u)
    screen.type("app")
    screen.press(:enter)
    assert_equal links.first, screen.state.picked

    { "\e(Bbold" => "(", "a\bab" => "aa" }.each do |item, unseen|
      screen = picker(item)
      screen.app.state.query = unseen
      screen.app.search
      assert_equal [], screen.state.found, item.inspect
      screen.app.state.query = item.include?("\b") ? "ab" : "bold"
      screen.app.search
      assert_equal [item], screen.state.found, item.inspect
    end
  end

  test "picker gives an item with a sequence that moves down one row, and picks it as it was" do
    ["\eE", "\eD", "\e[E", "\e[2B"].each do |down|
      screen = picker("a#{down}b", "c", "d")
      assert_match(/\AType to filter *\na +b *\nc *\nd *\n3\/3/, screen.to_s.sub(/\A.*?(?=Type)/m, ""), down.inspect)
      screen.press(:enter)
      assert_equal "a#{down}b", screen.state.picked
    end
  end

  test "picker keeps the colours of a line, and a form feed next to one" do
    screen = picker("\e[31mred\e[0m\f\e[32mgreen")
    assert_include screen.to_s, "\nred green\n"
    assert_equal :red, screen.style_at("red").fg
    assert_equal :green, screen.style_at("green").fg
  end

  test "files gives a line and a name with a sequence that moves down one row" do
    browsing do |screen|
      screen.app.state.entries = ["b\eEc.txt", "d"]
      screen.app.state.lines = ["a\e[Eb", "c\eDd", "e\e[2Bf", "\e[31mred\e[0m\f\e[32mgreen"]
      screen.app.state.kind = :text
      screen.deliver
      assert_match(/│ b +c\.txt +│.*\n│ d +│/, screen.to_s)
      assert_match(/1 a +b +│\n.*2 c +d +│\n.*3 e +f +│\n.*4 red green +│/, screen.to_s)
      assert_equal :red, screen.style_at("red").fg
      assert_equal :green, screen.style_at("green").fg
    end
  end

  test "picker matches only what is seen of a line with 8-bit sequences" do
    link = "\u009D8;;file:///home/zed/apple\u009Capple\u009D8;;\u009C"
    screen = picker(link)
    screen.type("zed")
    assert_equal [], screen.state.found
    screen.press(:ctrl_u)
    screen.type("apple")
    assert_equal [link], screen.state.found
  end

  test "picker finds accents written as separate characters, and picks the item as it was" do
    ["\u00E9", "e\u0301"].each do |query|
      screen = picker("cafe\u0301", "caf\u00E9", "cafe")
      screen.app.state.query = query
      screen.app.search
      assert_equal ["cafe\u0301", "caf\u00E9"], screen.state.found
      screen.press(:enter)
      assert_equal "cafe\u0301", screen.state.picked
    end
  end

  test "picker matches only what is seen of a coloured item, and shows and picks it as read" do
    red = "\e[31mred\e[0m"
    screen = picker(red, "\u009B1;32mgreen\u009Bm\e[K")
    ["3", "m", "[", "K"].each do |query|
      screen.press(:ctrl_u)
      screen.type(query)
      assert_empty screen.state.found, query
    end
    screen.press(:ctrl_u)
    screen.type("gn")
    assert_equal 1, screen.state.found.size
    screen.press(:ctrl_u)
    screen.type("rd")
    assert_equal [red], screen.state.found
    assert_equal :red, screen.style_at("red").fg
    screen.press(:enter)
    assert_equal red, screen.state.picked
  end

  test "picker gives an item with a line break one row, and picks it as it was" do
    items = ["\f", "\v", "\u0085", "\u2028", "\u2029"].map.with_index { |char, i| "n#{i}#{char}l" }
    screen = picker(*items)
    items.each_index { |i| assert_include screen.to_s, "n#{i} l\n" }
    assert_equal items.size + 2, rows(screen).size
    screen.press(:down, :enter)
    assert_equal items[1], screen.state.picked
  end

  test "dashboard keeps its bottom line to one row, its two labels apart" do
    [8, 10, 14].each do |width|
      screen = start(Dashboard, width: width, height: 20)
      screen.app.post { state.ticks = 120 }
      screen.deliver
      assert_match(/\A└/, rows(screen)[-2], width.to_s)
      assert_match(/ q: quit\z/, rows(screen).last, width.to_s)
    end
  end

  test "counter keeps its bottom line to one row on a narrow terminal" do
    screen = start(Counter, width: 20, height: 6)
    below = rows(screen).drop(3).reject(&:empty?)
    assert_equal 1, below.size
    assert_match(/\A\[ - \] \[ \+ \] q to/, below.first)
  end

  test "output shows only what follows the last carriage return, as a terminal does" do
    screen = start(Output, width: 30, height: 6)
    screen.app.post { add "10%\r20%\r100%" }
    screen.app.post { add "text\r\r" }
    screen.deliver
    assert_equal ["100%", "text"], screen.state.lines
    assert_match(/│100% +│\n│text +│/, screen.to_s)
  end

  test "output shows a line before its newline arrives" do
    screen = start(Output, width: 30, height: 6)
    screen.app.follow(RbConfig.ruby, "-e", "$stdout.sync = true; print 'Continue? '; sleep 30")
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
    sleep 0.01 until screen.deliver.to_s.include?("Continue?") || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    assert_include screen.to_s, "Continue?"
    assert_include screen.to_s, "running"
  ensure
    screen&.app&.stop
  end

  # What a command writes, one read at a time.
  def reading(screen, *reads)
    reads.each { |bytes| screen.app.post { receive bytes.b } }
    screen.deliver
    screen.state.lines
  end

  test "output replaces the unfinished line as more of it arrives" do
    screen = start(Output, width: 30, height: 6)
    assert_equal ["10%"], reading(screen, "10%\r")
    assert_equal ["20%"], reading(screen, "20%\r")
    assert_equal ["done", "next"], reading(screen, "done\r\nne", "xt")
    assert_equal ["done", "next", "last"], reading(screen, "\nlast\n")
  end

  test "output keeps a character cut between two reads for the next one" do
    screen = start(Output, width: 30, height: 6)
    assert_equal ["caf"], reading(screen, "caf\xC3")
    assert_equal ["café"], reading(screen, "\xA9")
    assert_equal ["café 🍎"], reading(screen, " \xF0\x9F", "\x8D\x8E\n")
    assert_equal ["café 🍎"], reading(screen, "\xE2")
    assert_equal ["café 🍎", "€"], reading(screen, "\x82\xAC")
  end

  test "output breaks an endless line without a newline, and keeps only what is still shown of a progress" do
    screen = start(Output, width: 30, height: 6)
    lines = reading(screen, *["x" * 16_384] * 9)
    assert_equal [65_536, 65_536, 16_384], lines.map(&:size)
    lines = reading(screen, "\n", *["#{"y" * 16_000}\r"] * 9)
    assert_equal ["y" * 16_000], lines.drop(3)
  end

  test "output does not cut a character where it breaks an endless line" do
    screen = start(Output, width: 30, height: 6)
    lines = reading(screen, "x#{"é" * 40_000}", "é\n")
    assert_equal "x#{"é" * 40_001}", lines.join
    assert(lines.all?(&:valid_encoding?))
  end

  test "output keeps a thousand lines in all, the unfinished one among them" do
    screen = start(Output, width: 30, height: 6)
    lines = reading(screen, (1..1002).map { |n| "line #{n}\n" }.join, "unfinished")
    assert_equal [1000, "line 4", "unfinished"], [lines.size, lines.first, lines.last]
    lines = reading(screen, " and finished\n")
    assert_equal [1000, "line 4", "unfinished and finished"], [lines.size, lines.first, lines.last]
  end

  test "output keeps an unfinished line when the command ends, whatever bytes end it" do
    screen = start(Output, width: 40, height: 6)
    screen.app.follow(RbConfig.ruby, "-e", "$stdout.write(%(one\\ncaf\\xE9))")
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
    sleep 0.01 until screen.deliver.state.note != "running" || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
    assert_equal "exited with 0", screen.state.note
    assert_equal ["one", "caf\uFFFD"], screen.state.lines.map(&:scrub)
  end

  # Starts the file browser on a path as `ruby examples/files.rb path` does, before it runs.
  def started_on(path)
    command = Object.new
    command.define_singleton_method(:new) { Files.new.tap { |app| app.visit(path) } }
    Kudamono::Testing.start(command, width: 80, height: 12).deliver
  end

  test "files opens the folder of a file it is started on, with the file selected" do
    browsing do |_, dir|
      screen = started_on(File.join(dir, "b.txt"))
      assert_equal dir, screen.state.folder
      assert_equal "b.txt", selected_entry(screen)
      assert_include screen.to_s, "1 line 1"
      screen = started_on(File.join(dir, "src"))
      assert_equal [File.join(dir, "src"), ["../", "main.rb"]], [screen.state.folder, screen.state.entries]
    end
  end

  test "files opens the nearest folder of a path that does not exist, and says so" do
    browsing do |_, dir|
      [File.join(dir, "src", "nope.rb"), File.join(dir, "src", "no", "such"), File.join(dir, "src", "main.rb", "x")].each do |path|
        screen = started_on(path)
        assert_equal File.join(dir, "src"), screen.state.folder, path
        assert_equal "../", selected_entry(screen)
        assert_include screen.to_s, "cannot open "
        screen.press(:down)
        assert_not_include screen.to_s, "cannot open "
      end
    end
  end

  test "files lists the hidden folder it comes back from, or the hidden file it is started on" do
    browsing do |screen, dir|
      Dir.mkdir(File.join(dir, ".config"))
      screen.app.browse(File.join(dir, ".config"))
      screen.deliver
      screen.press(:left)
      assert_equal ["../", ".config/", "doc/", "src/", "a.txt", "b.txt"], screen.state.entries
      assert_equal ".config/", selected_entry(screen)
      screen = started_on(File.join(dir, ".hidden"))
      assert_equal ["../", "doc/", "src/", ".hidden", "a.txt", "b.txt"], screen.state.entries
      assert_equal ".hidden", selected_entry(screen)
      # And it stays when the list is read again.
      edit_with(screen, "File.write(File.join(File.dirname(ARGV[0]), %(0.txt)), %(new))")
      assert_equal ".hidden", selected_entry(screen)
    end
  end

  test "files expands a tab to the next column that is a multiple of 4" do
    browsing do |screen, dir|
      File.write(File.join(dir, "tabs.txt"), "x\ty\nabc\td\nabcd\te\n\u65E5\tf\n\e[31mab\e[0m\a\tg\n\t\th\n")
      screen.app.browse(dir)
      screen.deliver
      select(screen, "tabs.txt")
      ["1 x   y ", "2 abc d ", "3 abcd    e ", "4 \u65E5  f ", "5 ab  g ", "6         h "].each do |line|
        assert_include screen.to_s, line
      end
    end
  end

  # A folder that can't be listed is made so for the block only, so that it can be deleted.
  def unreadable(folder, mode: 0)
    omit "root may read everything" if Process.uid.zero?
    begin
      File.chmod(mode, folder)
      yield
    ensure
      File.chmod(0o755, folder)
    end
  end

  test "files says it cannot open a folder that it enters and cannot read, until it moves on" do
    browsing do |screen, dir|
      folder = File.join(dir, "doc")
      unreadable(folder) do
        select(screen, "doc/")
        screen.press(:enter)
        assert_equal [folder, ["../"]], [screen.state.folder, screen.state.entries]
        assert_equal "cannot open #{folder}", screen.state.status
        assert_include screen.to_s, "cannot open "
        screen.press(:enter)
        assert_equal dir, screen.state.folder
        assert_not_include screen.to_s, "cannot open "
      end
    end
  end

  test "files says it cannot open the folder above when it cannot read it" do
    browsing do |screen, dir|
      select(screen, "src/")
      screen.press(:enter)
      # It can be passed through, but not listed.
      unreadable(dir, mode: 0o111) do
        [:left, :enter].each do |key|
          screen.app.browse(File.join(dir, "src"))
          screen.deliver
          screen.press(:home, key)
          assert_equal [dir, ["../"]], [screen.state.folder, screen.state.entries], key
          assert_equal "cannot open #{dir}", screen.state.status, key
        end
      end
    end
  end

  test "files says that it cannot open a folder it is started on and cannot read" do
    browsing do |_, dir|
      folder = File.join(dir, "doc")
      unreadable(folder) do
        screen = started_on(folder)
        assert_equal [folder, ["../"]], [screen.state.folder, screen.state.entries]
        assert_equal "cannot open #{folder}", screen.state.status
      end
    end
  end

  test "files takes a name that starts with a tilde as it is" do
    browsing do |_, dir|
      File.write(File.join(dir, "~x"), "tilde\n")
      Dir.chdir(dir) do
        screen = started_on("~x")
        assert_equal [dir, "~x"], [screen.state.folder, selected_entry(screen)]
        assert_include started_on("~nosuchuser").to_s, "cannot open "
      end
    end
  end

  def seen(lines) = lines.map { |line| Kudamono::Width.clean(line) }

  test "output shows a line that ends in a return followed by sequences that show nothing" do
    screen = start(Output, width: 30, height: 6)
    assert_equal ["abc", "Done"], seen(reading(screen, "abc\r\e[0m\nDone\r\e[?25h\n"))
    assert_equal ["abc", "Done", "", "100%"], seen(reading(screen, "100%\r\e[K\n10%\r20%\r100%\r\e[?25l\e[1;32m\n"))
    assert(screen.state.lines.none? { |line| line.include?("\r") })
  end

  test "output keeps the return of an unfinished line that only such sequences follow" do
    screen = start(Output, width: 30, height: 6)
    assert_equal ["abc"], seen(reading(screen, "abc\r\e[0m"))
    assert_equal ["de"], seen(reading(screen, "de\n"))
    # A sequence may be cut between two reads.
    assert_equal ["de", "fg", "hi"], seen(reading(screen, "fg\r\e[", "0m\nhi\r\e[?2", "5h\n"))
  end

  test "output does not pile up sequences and returns that show nothing" do
    screen = start(Output, width: 30, height: 6)
    reading(screen, *["abc#{"\r\e[0m" * 4_000}"] * 9)
    assert_equal ["abc"], seen(screen.state.lines)
    assert_operator screen.app.instance_variable_get(:@rest).bytesize, :<, 20
  end

  NOTHING_SHOWN = [
    "\e(B\e[m", "\e]9;4;0;0\e\\", "\e]0;title\a", "\a", "\0", "\x0E\x0F", "\e)0\e*B\e+A", "\e=\e>\e7\e8", "\e[2 q"
  ].freeze

  test "output keeps a line that ends in a return and only what shows nothing, however it is read" do
    NOTHING_SHOWN.each do |silent|
      bytes = "build\r#{silent}\n"
      1.upto(bytes.bytesize - 1) do |cut|
        screen = start(Output, width: 30, height: 6)
        first = seen(reading(screen, bytes.byteslice(0, cut)))
        assert_equal ["build"[0, cut]], first, "#{bytes.inspect} cut after #{cut}"
        assert_equal ["build"], seen(reading(screen, bytes.byteslice(cut..))), "#{bytes.inspect} cut after #{cut}"
      end
    end
  end

  test "output leaves a line blank that is erased after a return" do
    screen = start(Output, width: 30, height: 6)
    assert_equal ["", "", ""], seen(reading(screen, "abc\r\e[K\n", "abc\r\e[2K\n", "abc\r\e[J\e]0;t\a\n"))
  end

  test "output gets through a long run of unfinished titles quickly" do
    screen = start(Output, width: 30, height: 6)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    reading(screen, "abc\r#{"\e]0;" * 15_000}", "\n")
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
  end

  test "output bounds a title that never ends" do
    screen = start(Output, width: 30, height: 6)
    reading(screen, "abc\r\e]0;", *["x" * 16_384] * 9)
    assert_operator screen.app.instance_variable_get(:@rest).bytesize, :<=, 65_536
  end

  test "picker gives its list no more rows than leave the count in sight" do
    screen = picker(*(1..12).map { |n| "item #{n}" }, height: 6)
    assert_include screen.to_s, "12/12"
    screen.press(*[:down] * 9)
    assert_include screen.to_s, "item 10"
    assert screen.style_at("item 10").reverse
    assert_include screen.to_s, "12/12"
  end

  test "picker keeps a row for its list on the lowest of terminals" do
    screen = picker("one", "two", height: 2)
    screen.press(:down)
    screen.resize(30, 3)
    assert_include screen.to_s, "two"
    assert_include screen.to_s, "2/2"
  end

  test "picker shows a line that is not valid text, finds it and picks its own bytes" do
    screen = picker(*Picker.lines(StringIO.new("other\ncaf\xE9.txt\n".b)))
    assert_include screen.to_s, "caf\uFFFD.txt"
    screen.type("caf.txt")
    assert_equal 1, screen.state.found.size
    screen.press(:enter)
    assert_equal "caf\xE9.txt".b, screen.state.picked.b
  end

  test "output carries a colour on to the following lines until it is reset" do
    screen = start(Output, width: 30, height: 8)
    reading(screen, "\e[31mred\nstill\e[0m\nplain\n")
    assert_equal :red, screen.style_at("still").fg
    assert_nil screen.style_at("plain").fg
  end

  test "output keeps the colour that a carriage return prints over" do
    ["\e[32m10%\r20%", ["\e[32m10%\r", "20%"], ["\e[32m10%\r20%\r", "30%\r", "20%"]].each do |reads|
      screen = start(Output, width: 30, height: 6)
      reading(screen, *reads)
      assert_equal :green, screen.style_at("20%").fg, reads.inspect
    end
  end

  test "output carries the kind and colour of an underline on to the following lines" do
    screen = start(Output, width: 30, height: 8)
    reading(screen, "\e[4:3;58:5:1;9mred\nstill\n")
    assert_equal [:curly, 1, true], screen.style_at("still").to_h.values_at(:underline, :underline_colour, :strike)
  end

  test "output takes a reset that was printed over" do
    screen = start(Output, width: 30, height: 6)
    reading(screen, "\e[31mred\n\e[0m10%\r", "20%\n")
    assert_nil screen.style_at("20%").fg
  end

  test "output does not count an unfinished line twice" do
    screen = start(Output, width: 30, height: 6)
    reading(screen, "a\e[31mb", "c\e[0m", "d\n")
    assert_nil screen.style_at("a").fg
    assert_equal :red, screen.style_at("bc").fg
    assert_nil screen.style_at("d").fg
  end

  test "output keeps the carried colour short, however often it is set" do
    screen = start(Output, width: 30, height: 6)
    reading(screen, "\e[31m\e[39m\e[1m\n" * 500, "x\n")
    assert_operator screen.state.lines.last.bytesize, :<, 12
    assert screen.style_at("x").bold
  end

  test "output does not pile up colours that are printed over" do
    screen = start(Output, width: 30, height: 6)
    reading(screen, *["abc#{"\r\e[31m" * 4_000}"] * 9)
    assert_operator screen.app.instance_variable_get(:@rest).bytesize, :<, 40
    reading(screen, "\ndef\n")
    assert_equal :red, screen.style_at("def").fg
  end

  test "output breaks an endless line before a sequence, not inside one" do
    ["\e[31m", "\e]8;;http://a\e\\", "\e(B"].each do |sequence|
      1.upto(sequence.bytesize - 1) do |cut|
        screen = start(Output, width: 30, height: 6)
        head = "x" * (65_536 - cut)
        lines = reading(screen, "#{head}#{sequence}red line")
        assert_equal [head, "red line"], seen(lines), "#{sequence.inspect} cut after #{cut}"
      end
    end
  end

  test "output gets through an endless line of unfinished sequences" do
    screen = start(Output, width: 30, height: 6)
    ["\e[;;;;" * 20_000, "\e[#{";" * 100_000}", "\e]" * 50_000].each do |bytes|
      reading(screen, bytes, "\n")
    end
    assert_true screen.running?
  end

  test "files says in the pane's title that only the start of a file was read" do
    browsing do |screen, dir|
      File.write(File.join(dir, "big.log"), "x\n" * 131_073)
      File.write(File.join(dir, "whole.log"), "x\n" * 131_072)
      screen.app.browse(dir)
      screen.deliver
      select(screen, "big.log")
      assert_include screen.to_s, "big.log (first 256 KB)"
      select(screen, "whole.log")
      assert_not_include screen.to_s, "256 KB"
    end
  end

  # Has File.stat give a size of 0 for every file, as it does for those in /proc.
  def without_sizes
    stat = File.method(:stat)
    verbose, $VERBOSE = $VERBOSE, nil
    File.define_singleton_method(:stat) do |path|
      stat.call(path).tap { |found| found.define_singleton_method(:size) { 0 } }
    end
    yield
  ensure
    File.define_singleton_method(:stat, stat)
    $VERBOSE = verbose
  end

  test "files says that a file was cut even when its size is reported as 0" do
    browsing do |screen, dir|
      File.write(File.join(dir, "big.log"), "x\n" * 131_073)
      File.write(File.join(dir, "whole.log"), "x\n" * 131_072)
      screen.app.browse(dir)
      screen.deliver
      without_sizes do
        select(screen, "big.log")
        assert_include screen.to_s, "big.log (first 256 KB)"
        assert_equal 131_072, screen.state.lines.size
        select(screen, "whole.log")
        assert_not_include screen.to_s, "256 KB"
      end
    end
  end

  test "files takes a file for binary wherever its zero byte is in what it read" do
    browsing do |screen, dir|
      File.binwrite(File.join(dir, "late"), "#{"text\n" * 1000}\0\x01")
      screen.app.browse(dir)
      screen.deliver
      select(screen, "late")
      assert_include screen.to_s, "binary file"
    end
  end

  test "files says that it cannot edit a folder, the folder above or a broken link" do
    browsing do |screen, dir|
      File.symlink("nowhere", File.join(dir, "broken"))
      screen.app.browse(dir)
      screen.deliver
      { "src/" => File.join(dir, "src"), "../" => File.dirname(dir),
        "broken" => File.join(dir, "broken") }.each do |name, path|
        select(screen, name)
        screen.press("e")
        assert_equal "cannot edit #{path}", screen.state.status, name
      end
      screen.press(:up)
      assert_nil screen.state.status
    end
  end

  test "files says that there is nothing to list in a folder, rather than show a blank pane" do
    browsing do |screen, dir|
      File.delete(File.join(dir, "src", "main.rb"))
      File.write(File.join(dir, "src", ".keep"), "")
      select(screen, "src/")
      assert_include screen.to_s, "nothing to list"
    end
  end

  test "output takes a move to the start of the line like a carriage return" do
    ["\e[1G", "\e[G", "\e[0G", "\e[1000D"].each do |home|
      screen = start(Output, width: 30, height: 6)
      lines = reading(screen, "#{home}- a\e[0K", "#{home}\ ab\e[0K", "#{home}| abc\e[0K")
      assert_equal ["| abc"], seen(lines), home.inspect
    end
  end

  test "output takes such a move when it is cut between two reads" do
    screen = start(Output, width: 30, height: 6)
    assert_equal ["de"], seen(reading(screen, "abc\e[1", "Gde"))
  end

  test "output rewrites a spinner between lines, and keeps a move to another column" do
    screen = start(Output, width: 30, height: 8)
    lines = reading(screen, "start\n", "\e[2K\e[1G- a", "\e[2K\e[1G\ ab", "\e[2K\e[G| abc\n", "done\n")
    assert_equal ["start", "| abc", "done"], seen(lines)
    assert_equal "a\e[20Gb", reading(screen, "a\e[20Gb\n").last
  end

  test "output keeps the note of the command next to that of a paste" do
    screen = start(Output, width: 60, height: 6)
    screen.app.post { state.note = "exited with 1" }
    screen.deliver
    screen.paste("hey")
    assert_include screen.to_s, "exited with 1 · pasted 3 characters · q to quit"
  end

  test "files edits with $VISUAL before $EDITOR, unless it is blank" do
    browsing do |screen, dir|
      editor, visual = ENV.values_at("EDITOR", "VISUAL")
      writer = ->(text) { "#{RbConfig.ruby} -e 'File.write(ARGV[0], %(#{text}))'" }
      select(screen, "a.txt")
      ENV["VISUAL"], ENV["EDITOR"] = writer.call("visual"), nil
      screen.press("e")
      assert_equal "visual", File.read(File.join(dir, "a.txt"))
      ENV["VISUAL"], ENV["EDITOR"] = " ", writer.call("editor")
      screen.press("e")
      assert_equal "editor", File.read(File.join(dir, "a.txt"))
    ensure
      ENV["EDITOR"], ENV["VISUAL"] = editor, visual
    end
  end

  # The rows in sight must stay while the selection moves up through them.
  def assert_up_moves_the_selection(screen, from, to)
    before = rows(screen)
    row_of = ->(text) { rows(screen).index { |row| row.include?(text) } }
    assert screen.style_at(from).reverse
    was = row_of.call(from)
    screen.press(:up, :up)
    assert_equal before, rows(screen)
    assert screen.style_at(to).reverse
    assert_equal was - 2, row_of.call(to)
  end

  def assert_tab_leaves_the_typing(screen, field)
    screen.press(:tab)
    assert screen.app.focused?(field)
    screen.press(:shift_tab)
    assert screen.app.focused?(field)
  end

  test "todo moves the selection up through the rows in sight before it scrolls" do
    screen = start(Todo, width: 40, height: 10)
    1.upto(10) do |n|
      screen.type("item#{n}")
      screen.press(:enter)
    end
    assert_up_moves_the_selection(screen, "item10", "item8")
    assert_tab_leaves_the_typing(screen, :draft)
  end

  test "search moves the selection up through the rows in sight before it scrolls" do
    screen = start(Search, width: 60, height: 10)
    screen.press(*[:down] * 11)
    assert_up_moves_the_selection(screen, "Plum", "Peach")
    assert_tab_leaves_the_typing(screen, :query)
    screen.press(:enter)
    assert_false screen.app.focused?(:query)
    screen.press(:tab, :enter)
    assert screen.app.focused?(:query)
  end

  test "picker moves the selection up through the rows in sight before it scrolls" do
    screen = picker(*(1..30).map { |n| "item #{n}." })
    screen.press(*[:down] * 19)
    assert_up_moves_the_selection(screen, "item 20.", "item 18.")
    assert_tab_leaves_the_typing(screen, :query)
    screen.type("item")
    assert_match(/item 1\. *\nitem 2\./, screen.to_s)
    assert screen.style_at("item 1.").reverse
  end

  test "picker lines up the columns of tab separated lines, and picks them as they were" do
    screen = picker("4.0K\ta", "12M\tb", "\e[31mred\e[0m\tc")
    assert_match(/4\.0K    a *\n12M     b *\nred     c *\n3\/3/, screen.to_s)
    screen.press(:down, :enter)
    assert_equal "12M\tb", screen.state.picked
  end

  test "signup moves on to the password with enter in the name" do
    screen = start(Signup, width: 50, height: 12)
    screen.type("Ada")
    screen.press(:enter)
    assert screen.app.focused?(:password)
    assert_equal "", screen.state.message
  end

  test "files goes to the top and the end of a pane with g g and g e" do
    browsing do |screen|
      screen.press("g e")
      assert_equal "b.txt", selected_entry(screen)
      screen.press("g g")
      assert_equal "../", selected_entry(screen)
      select(screen, "b.txt")
      screen.press(:enter, "g e")
      assert_equal 39, screen.state.line
      screen.press("g g")
      assert_equal 0, screen.state.line
    end
  end

  test "files shows what can follow a g" do
    browsing do |screen|
      screen.press("g")
      assert_equal "g g: top  g e: end", rows(screen).last[/g g.*/]
      screen.press(:esc)
      assert screen.running?
    end
  end

  test "files opens with a double click what enter opens, and does it once" do
    browsing do |screen, dir|
      screen.double_click("src/")
      assert_equal File.join(dir, "src"), screen.state.folder
      screen.double_click("main.rb")
      assert screen.app.focused?(:text)
      screen.double_click("../")
      assert_equal dir, screen.state.folder
    end
  end

  test "files does nothing on a double click below the entries" do
    browsing do |screen, dir|
      screen.double_click(3, 8)
      assert_equal dir, screen.state.folder
      assert screen.app.focused?(:files)
    end
  end

  test "files shows a scrollbar on a text that does not all fit" do
    browsing do |screen|
      select(screen, "a.txt")
      assert_not_include screen.to_s, "┃"
      select(screen, "b.txt")
      assert_include screen.to_s, "┃"
    end
  end
end

class NewExamplesTest < AppTestCase
  test "chart fills its pane with bars and has a sparkline below" do
    screen = start(Chart, width: 40, height: 12)
    rows = screen.to_s.split("\n")
    assert_include rows.first, "Load"
    assert_match(/\A│[▁▂▃▄▅▆▇█ ]{38}│\z/, rows[-4])
    assert_match(/█{1}/, rows[-4])
    assert_match(/\Anow +\d+% +[▁▂▃▄▅▆▇█]{31}\z/, rows[-2])
    assert_equal "space: pause or go on  q: quit", rows.last
    screen.resize(60, 20)
    assert_match(/\A│.{58}│\z/, screen.to_s.split("\n")[-4])
  end

  test "chart moves with its timer until space pauses it" do
    screen = start(Chart, width: 40, height: 12)
    first = screen.to_s
    screen.advance(2)
    assert_equal 10, screen.state.tick - 100
    assert_not_equal first, screen.to_s
    screen.press(" ")
    paused = screen.to_s
    assert_include paused, "paused"
    screen.advance(2)
    assert_equal paused, screen.to_s
    screen.press(" ")
    screen.advance(1)
    assert_equal 115, screen.state.tick
    screen.press("q")
    assert_false screen.running?
  end

  def chatting
    screen = start(Chat, width: 50, height: 16)
    yield screen
  end

  test "chat sends what is typed, shows that Mika is typing, and then the answer" do
    chatting do |screen|
      assert screen.app.focused?(:draft)
      screen.type("I write a parser")
      screen.press(:enter)
      assert_equal "", screen.state.draft
      assert_include screen.to_s, "You  I write a parser"
      assert screen.style_at("You ").bold
      assert_include screen.to_s, "Mika is typing…"
      screen.advance(2)
      assert_not_include screen.to_s, "typing"
      assert_equal %w[Mika You Mika], screen.state.messages.map(&:first)
    end
  end

  test "chat ignores a blank message and answers a question in its own way" do
    chatting do |screen|
      screen.press(:enter)
      assert_equal 1, screen.state.messages.size
      screen.type("why?")
      screen.press(:enter)
      screen.advance(2)
      assert_include screen.state.messages.last.last, "Good question"
    end
  end

  test "chat ignores a message of Unicode spaces, and keeps the line breaks inside one" do
    chatting do |screen|
      screen.paste("\u3000\u00a0\n\u2003")
      screen.press(:enter)
      assert_equal 1, screen.state.messages.size
      screen.press(:ctrl_u, :ctrl_u, :ctrl_u)
      screen.app.state.draft = "\u3000one\n\ntwo\u3000"
      screen.deliver
      screen.press(:enter)
      assert_equal "one\n\ntwo", screen.state.messages.last.last
    end
  end

  test "chat follows the newest message and page up goes back" do
    chatting do |screen|
      8.times do |n|
        screen.type("message #{n}")
        screen.press(:enter)
        screen.advance(2)
      end
      assert_include screen.to_s, "message 7"
      assert_not_include screen.to_s, "Hi!"
      screen.press(*[:page_up] * 6)
      assert_include screen.to_s, "Hi!"
      screen.press(:esc)
      assert_false screen.running?
    end
  end

  test "chat scrolls to a message that is sent, and an answer leaves a scrolled list where it is" do
    chatting do |screen|
      8.times do |n|
        screen.type("message #{n}")
        screen.press(:enter)
        screen.advance(2)
      end
      screen.press(*[:page_up] * 6)
      screen.type("newest")
      screen.press(:enter)
      assert_include screen.to_s, "You  newest"
      screen.press(*[:page_up] * 6)
      screen.advance(2)
      assert_include screen.to_s, "Hi!"
    end
  end

  test "chat goes on in the draft with what is typed or pasted while the messages have the focus" do
    chatting do |screen|
      screen.type("Hel")
      footer = screen.to_s.lines.last
      screen.press(:home)
      screen.click("Hi!")
      assert_true screen.app.focused?(:messages)
      screen.type("l")
      assert_true screen.app.focused?(:draft)
      screen.type("o")
      assert_equal "Hello", screen.state.draft
      screen.press(:tab)
      screen.paste(" there")
      assert_true screen.app.focused?(:draft)
      screen.type("!")
      assert_equal "Hello there!", screen.state.draft
      assert_equal footer, screen.to_s.lines.last
    end
  end

  test "chat leaves other keys to the messages that have the focus" do
    chatting do |screen|
      screen.click("Hi!")
      screen.press(:up, :page_up, :home, :end, :enter, :backspace, :ctrl_u)
      assert_true screen.app.focused?(:messages)
      assert_equal "", screen.state.draft
      screen.press(:esc)
      assert_false screen.running?
    end
  end

  test "chat sends the draft with enter while the messages have the focus" do
    chatting do |screen|
      screen.type("Hello")
      screen.click("Hi!")
      screen.press(:enter)
      assert_equal ["You", "Hello"], screen.state.messages.last
      assert_equal "", screen.state.draft
      assert screen.app.focused?(:draft)
    end
  end

  test "chat deletes the last character with backspace while the messages have the focus" do
    chatting do |screen|
      screen.type("Hi e\u0301\u{1F469}\u200D\u{1F4BB}")
      screen.click("Hi!")
      screen.press(:backspace)
      assert_equal "Hi \u00E9", screen.state.draft.unicode_normalize(:nfc)
      assert screen.app.focused?(:draft)
      screen.type("!")
      assert_equal "Hi \u00E9!", screen.state.draft.unicode_normalize(:nfc)
    end
  end

  test "chat takes fullwidth and Arabic question marks for questions" do
    ["why？", "why؟"].each do |question|
      chatting do |screen|
        screen.type(question)
        screen.press(:enter)
        screen.advance(2)
        assert_include screen.state.messages.last.last, "Good question", question
      end
    end
  end

  def stock = start(Table, width: 60, height: 14)

  def names(screen) = screen.state.items.map(&:name)

  test "table edits its records and the total follows" do
    screen = stock
    assert_equal %w[Coffee Tea Sugar], names(screen)
    assert_include screen.to_s, "3 items · total 41.50"
    screen.type(" beans")
    assert_equal "Coffee beans", screen.state.items.first.name
    screen.press(:tab, :backspace)
    screen.type("4")
    assert_equal "4", screen.state.items.first.amount
    assert_include screen.to_s, "total 71.50"
    screen.press(:ctrl_underscore, :ctrl_underscore)
    assert_equal "2", screen.state.items.first.amount
    assert_include screen.to_s, "ctrl+_: undo"
  end

  test "table sorts by each column in turn and the focus stays with its record" do
    screen = stock
    screen.press(:ctrl_o)
    assert_equal %w[Coffee Sugar Tea], names(screen)
    screen.press(:ctrl_o)
    assert_equal %w[Coffee Tea Sugar], names(screen)
    assert_include screen.to_s, "sorted by amount"
    screen.press(:ctrl_o)
    assert_equal %w[Sugar Tea Coffee], names(screen)
    screen.type("!")
    assert_equal "Coffee!", screen.state.items.last.name
  end

  test "table adds a row, ready to be typed in, and deletes the one with the focus" do
    screen = stock
    screen.press(:ctrl_n)
    screen.type("Milk")
    assert_equal %w[Coffee Tea Sugar Milk], names(screen)
    screen.press(:shift_tab, :shift_tab, :shift_tab, :ctrl_d)
    assert_equal %w[Coffee Tea Milk], names(screen)
    screen.type("?")
    assert_equal "Milk?", screen.state.items.last.name
    screen.press(:ctrl_d, :ctrl_d, :ctrl_d, :ctrl_d)
    assert_equal [], screen.state.items
    assert_include screen.to_s, "0 items · total 0.00"
    screen.press(:esc)
    assert_false screen.running?
  end

  test "table counts a number that is not finite as 0, in the total and in sorting" do
    screen = stock
    coffee, tea, sugar = screen.state.items
    coffee.amount, coffee.price = "1e999", "0"
    tea.amount = "-1e999"
    screen.deliver
    assert_include screen.to_s, "total 1.00"
    screen.press(:ctrl_o, :ctrl_o)
    assert_equal ["Coffee", "Tea", "Sugar"], names(screen)
    assert_equal "4", sugar.amount
  end

  test "table counts a cost as 0 when it or the total would overflow" do
    screen = stock
    coffee, tea, = screen.state.items
    coffee.amount = coffee.price = "1e200"
    screen.deliver
    assert_include screen.to_s, "total 11.50"
    coffee.amount = tea.amount = "1e308"
    coffee.price = tea.price = "1"
    screen.deliver
    assert_no_match(/total (Inf|NaN)/, screen.to_s)
    assert_equal 1e308, screen.app.sum
  end

  test "table keeps the line with the total to one row" do
    screen = start(Table, width: 30, height: 14)
    screen.press(:ctrl_o)
    assert_match(/^3 items · total 41\.50 · .*…\ntab: next/, screen.to_s)
  end

  test "table keeps its records in sight with a huge total" do
    screen = start(Table, width: 40, height: 14)
    screen.state.items.first.price = "9e300"
    screen.deliver
    %w[Coffee Tea Sugar].each { |name| assert_include screen.to_s, name }
  end

  test "table says it is sorted only while its records are in that order" do
    screen = stock
    screen.press(:ctrl_o, :ctrl_n)
    screen.type("Bread")
    assert_not_include screen.to_s, "sorted by"
    screen.press(:ctrl_d)
    assert_include screen.to_s, "sorted by name"
    screen.type("!")
    assert_include screen.to_s, "sorted by name"
    screen.press(:ctrl_u)
    screen.type("aaa")
    assert_not_include screen.to_s, "sorted by"
    screen.press(:ctrl_o)
    assert_include screen.to_s, "sorted by name"
    screen.press(:ctrl_o)
    assert_include screen.to_s, "sorted by amount"
    screen.state.items.first.amount = "9"
    screen.deliver
    assert_not_include screen.to_s, "sorted by"
    screen.state.items.first.amount = screen.state.items[1].amount
    screen.deliver
    assert_include screen.to_s, "sorted by amount"
  end

  test "table reads a number out of range without a warning" do
    verbose, $VERBOSE = $VERBOSE, true
    stderr, $stderr = $stderr, StringIO.new
    assert_equal 0, Supply.number("1e999")
    assert_equal "", $stderr.string
    assert_equal true, $VERBOSE
  ensure
    $VERBOSE, $stderr = verbose, stderr
  end

  def stepping
    screen = Kudamono::Testing.start(Steps, width: 40, height: 10, inline: true)
    yield screen
  ensure
    screen&.app&.stop
  end

  test "steps says each step as it finishes, and quits after the last" do
    stepping do |screen|
      done = []
      screen.app.work([["Fetch", 1], ["Build", 2]]) { |seconds| done << seconds }.join
      screen.deliver
      assert_equal [1, 2], done
      assert_match(/\A✓ Fetch \d+\.\ds\n✓ Build \d+\.\ds\z/, screen.said)
      assert_false screen.running?
    end
  end

  test "steps quits when there are no steps" do
    stepping do |screen|
      thread = screen.app.work([])
      assert_kind_of Thread, thread
      thread.join
      screen.deliver
      assert_false screen.running?
      assert_false screen.state.working
      assert_equal "", screen.said
    end
  end

  test "steps shows a spinner and its progress while it works" do
    stepping do |screen|
      release = Thread::Queue.new
      screen.app.work([["Fetch", 1], ["Build", 2]]) { release.pop }
      release << true
      sleep 0.01 until screen.app.kudamono.posts.size >= 3
      screen.deliver
      assert_match(/\A⠋ Build\n█+░+ 1\/2\z/, screen.to_s)
      screen.advance(0.1)
      assert_include screen.to_s, "⠙ Build"
      screen.press("q")
      assert_false screen.running?
      assert_include screen.said, "stopped"
    end
  end

  test "steps stops its thread" do
    stepping do |screen|
      thread = screen.app.work([["Fetch", 1]]) { sleep }
      screen.app.stop
      assert_false thread.alive?
    end
  end

  test "steps says which step failed and why, runs no more, and quits" do
    stepping do |screen|
      done = []
      screen.app.work([["Fetch", 1], ["Build", 2], ["Check", 3]]) do |seconds|
        done << seconds
        raise "no compiler\nbacktrace" if seconds == 2
      end.join
      screen.deliver
      assert_equal [1, 2], done
      assert_match(/\A✓ Fetch \d+\.\ds\n✗ Build no compiler\z/, screen.said)
      assert_false screen.running?
      assert_false screen.state.working
      assert_true screen.state.failed
    end
  end

  test "steps does not take being stopped for a failure" do
    stepping do |screen|
      screen.app.work([["Fetch", 1]]) { sleep }
      screen.app.stop
      screen.deliver
      assert_false screen.state.failed
      assert_equal "", screen.said
    end
  end

  test "table rounds half a cent away from zero, whatever a float makes of it" do
    screen = stock
    { ["1.5", "0.35"] => "0.53", ["1.5", "1.13"] => "1.70", ["-1.5", "0.35"] => "-0.53" }.each do |(amount, price), total|
      screen.state.items.replace([Supply.new("Nails", amount, price)])
      screen.deliver
      assert_include screen.to_s, "total #{total}", "#{amount} x #{price}"
    end
  end

  test "table shows a total that rounds to nothing without a minus" do
    screen = stock
    screen.state.items.replace([Supply.new("Refund", "-0.001", "1")])
    screen.deliver
    assert_include screen.to_s, "total 0.00"
    screen.state.items.first.amount = "-0.01"
    screen.deliver
    assert_include screen.to_s, "total -0.01"
  end

  test "table keeps records that are equal in the column it sorts by in their order" do
    screen = stock
    # Cheap and dear by turns, so that sorting has something to move.
    screen.state.items.replace((1..40).map { |n| Supply.new("item #{n}", "1", n.odd? ? "2" : "1") })
    screen.state.sorted = :amount
    screen.press(:ctrl_o)
    expected = (1..40).partition(&:even?).flatten.map { |n| "item #{n}" }
    assert_equal expected, names(screen)
  end

  test "signup stops asking for both fields once the name or the password changes" do
    screen = start(Signup, width: 50, height: 12)
    screen.press(:tab, :enter)
    assert_include screen.to_s, "Name and password are required"
    screen.press(:shift_tab)
    screen.type("A")
    assert_not_include screen.to_s, "required"
    screen.press(:tab, :enter)
    assert_include screen.to_s, "required"
    screen.type("p")
    assert_not_include screen.to_s, "required"
  end

  test "todo selects the item it adds, and so scrolls a long list to it" do
    screen = start(Todo, width: 30, height: 7)
    6.times { |n| screen.type("item#{n}\r") }
    assert_include screen.to_s, "item5"
    assert screen.style_at("item5").reverse
  end

  test "steps has finished after every step, also when there is none" do
    [[["Fetch", 1], ["Build", 2]], []].each do |steps|
      stepping do |screen|
        screen.app.work(steps) { nil }.join
        screen.deliver
        assert_true screen.app.finished?
      end
    end
  end

  test "steps has not finished when it is stopped or a step fails" do
    stepping do |screen|
      screen.app.work([["Fetch", 1]]) { sleep }
      screen.press("q")
      assert_false screen.app.finished?
    end
    stepping do |screen|
      screen.app.work([["Fetch", 1]]) { raise "boom" }.join
      screen.deliver
      assert_false screen.app.finished?
    end
  end

  test "steps says that a step failed with a ScriptError, as with any other" do
    [NotImplementedError, LoadError].each do |error|
      stepping do |screen|
        screen.app.work([["Fetch", 1], ["Build", 2]]) { raise error, "not here" }.join
        screen.deliver
        assert_equal "✗ Fetch not here", screen.said
        assert_false screen.running?
        assert_true screen.state.failed
      end
    end
  end

  test "table reads a number with its point typed and no digit after it yet" do
    assert_equal [7, -7, 7], ["7.", "-7.", " 7. "].map { |text| Supply.number(text) }
    assert_equal [0, 0, 0], [".", "", "7.."].map { |text| Supply.number(text) }
  end

  test "table reads no hexadecimal number" do
    assert_equal [0, 0, 0, 0], ["0x10", "-0x1", "0X1p3", " +0x1"].map { |text| Supply.number(text) }
    assert_equal [1000, 0.5], ["1e3", "0.5"].map { |text| Supply.number(text) }
  end

  test "table leaves warnings on when it reads a hexadecimal number" do
    verbose, $VERBOSE = $VERBOSE, true
    Supply.number("0x10")
    assert_equal true, $VERBOSE
  ensure
    $VERBOSE = verbose
  end

  test "table keeps its header to one row on a narrow terminal" do
    screen = start(Table, width: 24, height: 8)
    rows = screen.to_s.split("\n")
    assert_match(/15\.00/, rows[2])
    assert_match(/3\.50/, rows[3])
  end

  test "dashboard keeps each service to one row on a narrow terminal" do
    [14, 20].each do |width|
      screen = start(Dashboard, width: width, height: 14)
      rows = screen.to_s.split("\n")
      database = rows.index { |row| row.start_with?("│datab") }
      assert_match(/\A│name/, rows[database - 2], width.to_s)
      assert_match(/\A│cache/, rows[database + 1], width.to_s)
    end
  end

  test "steps gives the first line of a failure's message that is not blank" do
    { "\nboom\nbacktrace" => "✗ Fetch boom", "\n \u3000\u00A0\r\nboom" => "✗ Fetch boom",
      "\n\u3000\n \n" => "✗ Fetch RuntimeError", "\n\xFF boom" => "✗ Fetch \uFFFD boom" }.each do |message, said|
      stepping do |screen|
        screen.app.work([["Fetch", 1]]) { raise message }.join
        screen.deliver
        assert_equal said, screen.said, message.inspect
      end
    end
  end

  test "steps names the error's class when its message gives no reason" do
    ["", " \n\u3000", "\e[0m"].each do |message|
      stepping do |screen|
        screen.app.work([["Fetch", 1]]) { raise ArgumentError, message }.join
        screen.deliver
        assert_equal "✗ Fetch ArgumentError", screen.said, message.inspect
      end
    end
  end

  test "steps says that it is stopped with Ctrl+C, as with q and Esc" do
    ["q", :esc, :ctrl_c].each do |key|
      stepping do |screen|
        screen.app.work([["Fetch", 1]]) { sleep }
        screen.press(key)
        assert_equal "stopped", screen.said, key.inspect
        assert_false screen.running?
      end
    end
  end

  test "steps reports a step that overflows the stack" do
    stepping do |screen|
      screen.app.work([["Fetch", 1]]) { raise SystemStackError, "stack level too deep" }.join
      screen.deliver
      assert_equal "\u2717 Fetch stack level too deep", screen.said
      assert_false screen.running?
    end
  end

  test "steps gives a reason from a message in another encoding, or behind escape sequences" do
    { "bad".encode("UTF-16LE") => "\u2717 Fetch bad",
      "\e[0m\n\e[31mreal reason\e[0m" => "\u2717 Fetch real reason" }.each do |message, said|
      stepping do |screen|
        # A step that fails to report its failure would leave the thread dead.
        screen.app.work([["Fetch", 1]]) { raise message }.join
        screen.deliver
        assert_equal said, screen.said, message.inspect
      end
    end
  end

  test "table reads no number with underscores" do
    assert_equal [0, 0, 0], ["1_000", "1_0.5", "1e1_0"].map { |text| Supply.number(text) }
  end

  test "table sorts by the same field again when its records are out of that order" do
    screen = stock
    screen.press(:ctrl_o, :ctrl_u)
    screen.type("zzz")
    assert_not_include screen.to_s, "sorted by"
    screen.press(:ctrl_o)
    assert_equal %w[Sugar Tea zzz], names(screen)
    assert_include screen.to_s, "sorted by name"
    screen.press(:ctrl_o)
    assert_include screen.to_s, "sorted by amount"
  end

  test "table stays in the same column when it deletes a row" do
    { 1 => :amount, 2 => :price }.each do |tabs, field|
      screen = stock
      screen.press(*[:tab] * tabs, :ctrl_d)
      tea = screen.state.items.first
      assert screen.app.focused?(screen.app.cell(tea, field)), field.to_s
    end
  end

  test "table reads a number with thousands separators" do
    assert_equal [1000, 12_345.5, -1_234_567], ["1,000", " 12,345.50 ", "-1,234,567"].map { |text| Supply.number(text) }
    assert_equal [0] * 5, ["1,5", "1,00", ",100", "1,0000", "1.5,000"].map { |text| Supply.number(text) }
  end

  test "table sorts names with accented letters among the others" do
    screen = stock
    screen.state.items.zip(["Fruit", "Éclair", "Açúcar"]) { |item, name| item.name = name }
    screen.state.items << Supply.new("Azeite", "1", "1")
    screen.deliver
    screen.press(:ctrl_o)
    assert_equal ["Açúcar", "Azeite", "Éclair", "Fruit"], names(screen)
    assert_include screen.to_s, "sorted by name"
    screen.state.items.first.name = "Z\xFF".dup.force_encoding(Encoding::UTF_8)
    assert_nothing_raised { screen.app.sorted? }
  end

  test "chat brings back what was sent with up" do
    chatting do |screen|
      %w[one two].each do |text|
        screen.type(text)
        screen.press(:enter)
      end
      screen.press(:up)
      assert_equal "two", screen.state.draft
      screen.press(:up)
      assert_equal "one", screen.state.draft
    end
  end

  test "chat shows a scrollbar once the messages do not all fit" do
    chatting do |screen|
      assert_not_include screen.to_s, "┃"
      8.times do |n|
        screen.type("message #{n}")
        screen.press(:enter)
      end
      assert_include screen.to_s, "┃"
    end
  end

  test "todo strikes through what ctrl+t marks as done, and keeps the mark with its item" do
    screen = start(Todo, width: 50, height: 10)
    screen.type("Milk")
    screen.press(:enter, :ctrl_t)
    assert screen.style_at("Milk").strike
    assert_false screen.style_at("Buy fruit").strike
    screen.press(:up, :ctrl_d)
    assert screen.style_at("Milk").strike
    screen.press(:ctrl_t)
    assert_false screen.style_at("Milk").strike
  end

  test "todo marks nothing as done in an empty list" do
    screen = start(Todo, width: 50, height: 10)
    screen.press(:ctrl_d, :ctrl_t)
    screen.type("Milk")
    screen.press(:enter)
    assert_false screen.style_at("Milk").strike
  end

  test "search shows a scrollbar when the fruit do not all fit" do
    screen = start(Search, width: 40, height: 10)
    assert_include screen.to_s, "┃"
    screen.type("ap")
    assert_not_include screen.to_s, "┃"
  end

  test "steps tells the terminal how far it is, and clears that at the end" do
    stepping do |screen|
      release = Thread::Queue.new
      thread = screen.app.work([["Fetch", 1], ["Build", 2]]) { release.pop }
      release << true
      sleep 0.01 until screen.app.kudamono.posts.size >= 3
      screen.deliver
      assert_equal 0.5, screen.progress
      release << true
      thread.join
      screen.deliver
      assert_nil screen.progress
    end
  end

  test "steps clears the progress when a step fails" do
    stepping do |screen|
      release = Thread::Queue.new
      thread = screen.app.work([["Fetch", 1]]) { raise "no" if release.pop }
      screen.deliver
      assert_equal 0, screen.progress
      release << true
      thread.join
      screen.deliver
      assert_nil screen.progress
    end
  end

  test "steps notifies when all are done, but not when one fails or there are none" do
    stepping do |screen|
      screen.app.work([["Fetch", 1], ["Build", 2]]) { nil }.join
      screen.deliver
      assert_equal ["All steps done"], screen.notified
    end
    stepping do |screen|
      screen.app.work([["Fetch", 1]]) { raise "no" }.join
      screen.deliver
      assert_empty screen.notified
    end
    stepping do |screen|
      screen.app.work([]).join
      screen.deliver
      assert_empty screen.notified
    end
  end

  test "signup underlines the error, and not the welcome" do
    screen = start(Signup, width: 50, height: 12)
    screen.press(:tab, :enter)
    look = screen.style_at("Name and password are required")
    assert_equal [:curly, :red], [look.underline, look.underline_colour]
    screen.press(:shift_tab)
    screen.type("Ada")
    screen.press(:tab)
    screen.type("secret")
    screen.press(:enter)
    assert_false screen.style_at("Welcome").underline
  end

  test "output scrolls long lines sideways" do
    screen = start(Output, width: 30, height: 6)
    screen.app.receive("#{"a" * 30}END\n")
    screen.deliver
    assert_not_include screen.to_s, "END"
    screen.press(:end)
    assert_include screen.to_s, "END"
    screen.press(:home)
    assert_not_include screen.to_s, "END"
  end

  test "chat brings back a draft sent with enter while the messages have the focus" do
    chatting do |screen|
      send_from_messages = lambda do |text|
        screen.type(text)
        screen.click("Hi!")
        screen.press(:enter)
      end
      screen.type("hi")
      screen.press(:enter)
      send_from_messages.call("hi")
      send_from_messages.call("there")
      send_from_messages.call("   ")
      assert_equal %w[hi there], screen.state.sent
      screen.app.focus(:draft)
      screen.deliver.press(:ctrl_u, :up)
      assert_equal "there", screen.state.draft
      screen.press(:up)
      assert_equal "hi", screen.state.draft
    end
  end

  test "chat keeps nothing of a blank draft for up to bring back" do
    chatting do |screen|
      screen.type("   ")
      screen.press(:enter)
      assert_equal [], screen.state.sent
      screen.press(:ctrl_u)
      screen.type("hi")
      screen.press(:enter)
      screen.paste("  \n ")
      screen.press(:enter)
      assert_equal ["hi"], screen.state.sent
    end
  end
end
