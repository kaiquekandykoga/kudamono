# frozen_string_literal: true

require "app_helper"
require_relative "../../examples/counter"
require_relative "../../examples/todo"
require_relative "../../examples/dashboard"
require_relative "../../examples/signup"
require_relative "../../examples/output"
require_relative "../../examples/search"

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
end
