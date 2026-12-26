# frozen_string_literal: true

require "widget_helper"

class LabelTest < WidgetTestCase
  # What is on the row: the style of each column, grouped where it is the same.
  def runs(node, width, height = 1, row = 0)
    cells = paint(node, width, height).send(:rows)[row]
    cells.chunk_while { |a, b| a.style == b.style }.map { |same| [same.map(&:char).join, same.first.style] }
  end

  def style(**options) = Kudamono::Style.new(**options)

  test "text is drawn in the colours it carries" do
    assert_equal [["ok", style(fg: :green)], [" no", style]], runs(label("\e[32mok\e[0m no"), 5)
  end

  test "leading spaces keep their own colour after trailing spaces were dropped" do
    node = label("ab\e[41m   \e[0m\n\e[42m  \e[0mcd", wrap: true)
    assert_equal [["  ", style(bg: :green)], ["cd ", style]], runs(node, 5, 2, 1)
  end

  test "a one column label with colours draws the same characters as a plain one" do
    plain = "a\u6F221\uFE0F\u20E31 \u{1F468}\u200D\u{1F469}e\u0301  \u200D \u0903x\n\u6F22b"
    coloured = plain.each_char.map.with_index { |char, i| "\e[#{31 + (i % 6)}m#{char}" }.join
    [true, false].each do |wrap|
      assert_equal lines(label(plain, wrap: wrap), 1, 12), lines(label(coloured, wrap: wrap), 1, 12), "wrap: #{wrap}"
    end
  end

  test "drawing twice gives the same colours" do
    node = label("\e[31mab\e[32mcd")
    expected = [["ab", style(fg: :red)], ["cd", style(fg: :green)]]
    2.times { assert_equal expected, runs(node, 4) }
  end

  test "a cluster that wrapping splits at a space is still drawn" do
    node = label("\e[31m \u0903x")
    assert_equal [["x", style(fg: :red)]], runs(node, 1, 2, 1)
  end

  test "colours sit on top of the label's style, which a reset goes back to" do
    own = { fg: :blue, bg: :white, reverse: true, dim: true }
    node = label("a\e[31;1mb\e[0mc\e[39;49;22;27md", **own)
    assert_equal [["a", style(**own)], ["b", style(**own, fg: :red, bold: true)], ["cd", style(**own)]], runs(node, 4)
  end

  test "a background painted behind keeps showing" do
    canvas = Kudamono::Canvas.new(3, 1)
    canvas.write(0, 0, "   ", style(bg: :blue))
    label("\e[31ma\e[0mb").render(canvas, Kudamono::Rect.new(0, 0, 3, 1))
    assert_equal [style(fg: :red, bg: :blue), style(bg: :blue), style(bg: :blue)], canvas.send(:rows)[0].map(&:style)
  end

  test "coloured lines are aligned like plain ones" do
    assert_equal [["    ", style], ["ab", style(fg: :red)]], runs(label("\e[31mab", align: :right), 6)
    assert_equal [["  ", style], ["ab", style(fg: :red)], ["  ", style]], runs(label("\e[31mab", align: :center), 6)
  end

  test "a colour carries across wrapped and separate lines, and not to other labels" do
    node = label("ab \e[31mcd ef\ngh")
    assert_equal [["ab ", style]], runs(node, 3, 4, 0)
    (1..3).each { |row| assert_equal style(fg: :red), runs(node, 3, 4, row)[0][1], row.to_s }
    assert_equal ["ab", "cd", "ef", "gh"], lines(node, 3, 4).map(&:rstrip)
    assert_equal [["gh", style]], runs(label("gh"), 2)
  end

  test "lines that are not wrapped keep their colours past a truncated one" do
    node = label("a\e[31mbcd\e[32mef\n\ng\e[0mh", wrap: false)
    assert_equal [["a", style], ["bc", style(fg: :red)]], runs(node, 3, 3, 0)
    assert_equal [["g", style(fg: :green)], ["h ", style]], runs(node, 3, 3, 2)
  end

  test "a colour change inside a chopped word lands where it was" do
    node = label("abc\e[31mdef")
    assert_equal [["ab", style]], runs(node, 2, 3, 0)
    assert_equal [["c", style], ["d", style(fg: :red)]], runs(node, 2, 3, 1)
    assert_equal [["ef", style(fg: :red)]], runs(node, 2, 3, 2)
  end

  test "wide and accented characters keep their columns next to colour changes" do
    node = label("漢\e[31m字e\e[32m\u0301é\e[0mz")
    assert_equal ["漢字e\u0301éz"], lines(node, 7, 1)
    assert_equal [["漢", style], ["字e\u0301", style(fg: :red)], ["é", style(fg: :green)], ["z", style]], runs(node, 7)
  end

  test "empty text and text of only sequences are one empty line, as an empty label" do
    ["", "\e[31m", "\e[2J\e[0m"].each do |text|
      assert_equal lines(label(""), 4, 1), lines(label(text), 4, 1), text.inspect
      assert_equal [0, 1], [label(text).natural_width(9), label(text).natural_height(9)], text.inspect
    end
  end

  test "natural size ignores the sequences" do
    node = label("\e[38;2;1;2;3mab\e[0m\nc")
    assert_equal [2, 2], [node.natural_width(9), node.natural_height(9)]
  end

  test "only sequences made by Kudamono reach the terminal" do
    bytes = paint(label("\e[2J\e]0;x\a\e[?25h\e[31;5;58;5;1mred\a"), 5, 1).diff(nil)
    assert_equal "\e[0m\e[2J\e[1;1H\e[0;31mred\e[0m  \e[0m", bytes
  end

  test "a long text with many colours is wrapped and coloured to the last row" do
    node = label("\e[31ma\e[32mb " * 50_000)
    assert_equal [("ab " * 13).rstrip] * 20, lines(node, 40, 20)
    assert_equal [["a", style(fg: :red)], ["b ", style(fg: :green)]], runs(node, 40, 20, 19).first(2)
  end

  test "a wide character that is not wrapped does not break one column" do
    assert_equal ["", "a"], lines(label("\e[31m漢\na", wrap: false), 1, 2)
  end

  test "a cluster that wrapping joins across a dropped character is drawn whole" do
    node = label("a  \e[32m\u200D")
    assert_equal ["a\u200D"], lines(node, 1, 1)
  end

  test "a cluster takes the colour it starts with" do
    node = label("\e[31me\e[32m\u0301x\u{1F468}\u200D\e[34m\u{1F469}y")
    assert_equal [["e\u0301", style(fg: :red)], ["x\u{1F468}\u200D\u{1F469}", style(fg: :green)],
                  ["y", style(fg: :blue)]], runs(node, 5)
  end

  test "a coloured label breaks where spaces were dropped" do
    node = label("\e[31mab  \e[32mc")
    assert_equal [["ab", style(fg: :red)], [" ", style]], runs(node, 3, 2, 0)
    assert_equal [["c", style(fg: :green)], ["  ", style]], runs(node, 3, 2, 1)
  end

  test "string sequences in a coloured text leave nothing behind" do
    text = "\e[31ma\ePq\e\\b\e_G\e\\c"
    assert_equal [["abc", style(fg: :red)]], runs(label(text), 3)
    assert_equal Kudamono::Width.clean(text), Kudamono::Ansi.parse(text).map(&:first).join
  end

  test "a sequence passed through tmux leaves nothing in a label" do
    text = "\e[31ma\ePtmux;\e\e]52;c;eA==\e\e\\\e\\bc"
    assert_equal [["abc", style(fg: :red)]], runs(label(text), 3)
  end

  test "two byte sequences in a coloured text leave nothing behind" do
    text = "\e[31ma\e7b\e=c"
    assert_equal [["abc", style(fg: :red)]], runs(label(text), 3)
    assert_equal Kudamono::Width.clean(text), Kudamono::Ansi.parse(text).map(&:first).join
  end

  test "8-bit SGR sequences colour a label" do
    assert_equal [["red", style(fg: :red)], [".", style]], runs(label("\u009B31mred\u009B0m."), 4)
  end

  test "a coloured bar of spaces is drawn when wrapped" do
    assert_equal [["x", style], ["   ", style(bg: :red)], [" ", style]], runs(label("x\e[41m   \e[0m"), 5)
  end

  test "a coloured label that breaks at a Unicode space keeps its colours" do
    node = label("\e[31mab\u2003\e[32mcd")
    assert_equal [["ab", style(fg: :red)], ["  ", style]], runs(node, 4, 2, 0)
    assert_equal [["cd", style(fg: :green)], ["  ", style]], runs(node, 4, 2, 1)
  end

  test "a reverse from the text flips the label's own reverse" do
    assert_equal [["a", style(reverse: true)], ["b", style], ["c", style(reverse: true)]],
                 runs(label("a\e[7mb\e[0mc", reverse: true), 3)
    assert_equal [["a", style], ["b", style(reverse: true)]], runs(label("a\e[7mb"), 2)
  end

  test "a nil align is the default, left" do
    assert_equal ["ab"], lines(label("ab", align: nil), 4, 1)
    assert_raise(ArgumentError) { label("ab", align: false) }
  end

  # Counts the rows that are written to.
  class Recorder < Kudamono::Canvas
    def rows_written = @rows_written ||= []

    def write(x, y, *)
      rows_written << y
      super
    end
  end

  def written(node, y, height)
    canvas = Recorder.new(3, 4)
    node.render(canvas, Kudamono::Rect.new(0, y, 3, height))
    [canvas.rows_written.uniq, canvas.to_s.split("\n", -1)]
  end

  test "wrap: nil is the default, to wrap" do
    assert_equal %w[ab cd], lines(label("ab cd", wrap: nil), 3, 2)
    assert_equal ["ab", ""], lines(label("ab cd", wrap: false), 3, 2)
  end

  test "only the rows inside the canvas are written" do
    text = Array.new(100) { |n| n.to_s }.join("\n")
    [text, "\e[31m#{text}\e[m"].each do |content|
      rows, shown = written(label(content), -50, 100)
      assert_equal [0, 1, 2, 3], rows
      assert_equal %w[50 51 52 53], shown
      assert_equal [], written(label(content), 4, 100).first
      assert_equal [], written(label(content), -100, 100).first
    end
  end

  test "a coloured label scrolled into a paragraph keeps its colours" do
    node = label("\e[31maa bb\ncc\e[32m dd\nee")
    canvas = Kudamono::Canvas.new(2, 3)
    node.render(canvas, Kudamono::Rect.new(0, -1, 2, 6))
    expected = Kudamono::Canvas.new(2, 3)
    expected.write(0, 0, "bb", Kudamono::Style.new(fg: :red))
    expected.write(0, 1, "cc", Kudamono::Style.new(fg: :red))
    expected.write(0, 2, "dd", Kudamono::Style.new(fg: :green))
    assert_equal expected.diff(nil), canvas.diff(nil)
  end

  test "the blank area of a label is not underlined" do
    [{ bg: :blue }, { reverse: true }].each do |options|
      cells = paint(label("hi", underline: true, **options), 4, 2).send(:rows).flatten
      assert_equal [true, true] + [false] * 6, cells.map { |cell| cell.style.underline }, options.inspect
      assert_equal [options[:bg]] * 8, cells.map { |cell| cell.style.bg }, options.inspect
      assert_equal [!!options[:reverse]] * 8, cells.map { |cell| cell.style.reverse }, options.inspect
    end
  end

  test "ellipsis cuts a line that is too wide at its end" do
    node = label("a very long line\nshort", wrap: :ellipsis)
    assert_equal ["a very lon\u2026", "short"], lines(node, 11, 2).map(&:rstrip)
  end

  test "ellipsis leaves a line that fits exactly, and no space before the dots" do
    assert_equal ["a very"], lines(label("a very", wrap: :ellipsis), 6, 1)
    assert_equal ["a very\u2026"], lines(label("a very long", wrap: :ellipsis), 8, 1).map(&:rstrip)
    assert_equal ["\u2026"], lines(label("ab", wrap: :ellipsis), 1, 1)
  end

  test "ellipsis never halves a wide character, and its natural size is the whole text's" do
    node = label("\u6F22\u5B57\u6F22\u5B57\nab", wrap: :ellipsis)
    assert_equal "\u6F22\u5B57\u2026", lines(node, 6, 1).first.rstrip
    assert_equal "a\u2026", lines(label("a\u{1F600}b", wrap: :ellipsis), 3, 1).first.rstrip
    assert_equal [8, 2], [node.natural_width(20), node.natural_height(20)]
    assert_equal 2, node.natural_height(3)
  end

  test "middle cuts a line that is too wide in its middle, the start getting the odd column" do
    assert_equal ["lib/ku\u2026el.rb"], lines(label("lib/kudamono/widgets/label.rb", wrap: :middle), 12, 1)
    assert_equal ["ab\u2026gh"], lines(label("abcdefgh", wrap: :middle), 5, 1)
    assert_equal ["abc\u2026gh"], lines(label("abcdefgh", wrap: :middle), 6, 1)
    assert_equal ["\u2026"], lines(label("abc", wrap: :middle), 1, 1)
    assert_equal ["a\u2026"], lines(label("abc", wrap: :middle), 2, 1)
    assert_equal ["abc"], lines(label("abc", wrap: :middle), 3, 1)
  end

  test "middle never halves wide characters and gives the end what the start could not use" do
    assert_equal ["\u6F22\u2026\u5B57"], lines(label("\u6F22\u5B57\u6F22\u5B57", wrap: :middle), 5, 1)
    assert_equal ["a\u2026def"], lines(label("a\u6F22bcdef", wrap: :middle), 5, 1)
    assert_equal ["e\u0301\u2026\u{1F600}"], lines(label("e\u0301\u{1F600}x\u{1F600}", wrap: :middle), 4, 1)
  end

  test "trailing spaces are not text to cut" do
    assert_equal ["abcd"], lines(label("abcd     ", wrap: :ellipsis), 6, 1)
    assert_equal ["abcd\u2026hij"], lines(label("abcdefghij\u3000         ", wrap: :middle), 8, 1)
    assert_equal ["  abcd"], lines(label("abcd     ", wrap: :ellipsis, align: :right), 6, 1)
    assert_equal ["  ab\u2026"], lines(label("  abcdef   ", wrap: :ellipsis), 5, 1)
  end

  test "a padded coloured line keeps the colours of its end when cut in the middle" do
    node = label("\e[31mabcdefg\e[32mhij\e[0m          ", wrap: :middle)
    assert_equal [["abcd\u2026", style(fg: :red)], ["hij", style(fg: :green)]], runs(node, 8)
  end

  test "cut lines are aligned as cut" do
    assert_equal [" \u6F22\u2026"], lines(label("\u6F22\u5B57\u6F22", wrap: :ellipsis, align: :right), 4, 1)
    assert_equal ["  ab\u2026"], lines(label("ab \u6F22\u5B57", wrap: :ellipsis, align: :right), 5, 1)
  end

  test "a wrap that is not known is refused, and other true values wrap" do
    [:foo, "ellipsis"].each do |wrap|
      error = assert_raise(ArgumentError) { label("a", wrap: wrap) }
      assert_equal "unknown wrap #{wrap.inspect}", error.message
    end
    assert_equal %w[ab cd], lines(label("ab cd", wrap: 1), 3, 2)
  end

  test "a cut keeps the colours, the dots taking the look before them" do
    text = "ab\e[31mcd\e[32mefgh\e[34mij"
    assert_equal [["ab", style], ["cd\u2026", style(fg: :red)]], runs(label(text, wrap: :ellipsis), 5)
    assert_equal [["ab", style], ["c\u2026", style(fg: :red)], ["ij", style(fg: :blue)]],
                 runs(label(text, wrap: :middle), 6)
    assert_equal [["\u2026", style]], runs(label(text, wrap: :ellipsis), 1)
    assert_equal [["\u2026", style(fg: :red)]], runs(label("\e[31mabc", wrap: :middle), 1)
  end

  test "a cut coloured line keeps its looks past clusters and on every line" do
    node = label("\e[31me\u0301\u6F22\e[32mx\u6F22\nab", wrap: :middle)
    assert_equal [["e\u0301\u2026", style(fg: :red)], ["\u6F22", style(fg: :green)]], runs(node, 4, 2, 0)
    assert_equal [["ab", style(fg: :green)], ["  ", style]], runs(node, 4, 2, 1)
  end

  test "a very long line is cut quickly" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ["a" * 100_000, "\u6F22" * 100_000, "\e[31m#{"ab " * 33_000}"].each do |text|
      %i[ellipsis middle].each { |wrap| 3.times { paint(label(text, wrap: wrap), 20, 1) } }
    end
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 10
  end

  test "an array is spans joined as one text, each with its style" do
    node = label(["Press ", ["q", { bold: true }], " to ", :quit, ["!"]])
    assert_equal ["Press q to quit!"], lines(node, 16, 1)
    assert_equal [["Press ", style], ["q", style(bold: true)], [" to quit!", style]], runs(node, 16)
    assert_equal [["ab", style]], runs(label([["a"], "b"]), 2)
    assert_equal 16, node.natural_width(40)
  end

  test "span styles go on top of the label's, false turning off" do
    node = label(["a", ["b", { bold: false, fg: :red }], ["c", { fg: false, reverse: false }]],
                 bold: true, fg: :blue, reverse: true)
    own = { bold: true, fg: :blue, reverse: true }
    assert_equal [["a", style(**own)], ["b", style(**own, bold: false, fg: :red)],
                  ["c", style(bold: true)]], runs(node, 3)
  end

  test "nil and false in place of a span's styles mean none" do
    [nil, false].each do |none|
      assert_equal runs(label([["ab"]]), 4), runs(label([["ab", none]]), 4), none.inspect
    end
  end

  test "spans of another shape and unknown styles are refused when the label is made" do
    { [[]] => "a span is a text or [text, style hash], not []",
      [["a", :red]] => "a span is a text or [text, style hash], not [\"a\", :red]",
      [["a", {}, 1]] => "a span is a text or [text, style hash], not [\"a\", {}, 1]",
      [[["a"], {}]] => "a span is a text or [text, style hash], not [[\"a\"], {}]",
      [["a", { colour: :red }]] => "unknown style :colour",
      [["a", { fg: :mauve }]] => "unknown colour :mauve" }.each do |content, message|
      error = assert_raise(ArgumentError, content.inspect) { label(content) }
      assert_equal message, error.message
    end
  end

  test "an empty array is an empty label" do
    assert_equal lines(label(""), 4, 1), lines(label([]), 4, 1)
    assert_equal [0, 1], [label([]).natural_width(9), label([]).natural_height(9)]
  end

  test "colours in a span's text go on top of its style and end with it" do
    node = label([["a\e[31mb\e[1mc", { fg: :blue, underline: true }], "d"])
    assert_equal [["a", style(fg: :blue, underline: true)], ["b", style(fg: :red, underline: true)],
                  ["c", style(fg: :red, underline: true, bold: true)], ["d", style]], runs(node, 4)
  end

  test "span text is cleaned, and its newlines break the line" do
    node = label([["a\e]52;c;eA==\a\a\nb", { fg: :red }], "c\td\e"])
    assert_equal ["a", "bc d"], lines(node, 5, 2)
    assert_equal [["bc", style(fg: :red)]], runs(label(["x\n", ["bc", { fg: :red }]]), 2, 2, 1)
  end

  test "spans wrap, align and are cut as one text" do
    spans = ["ab c", ["d ef", { fg: :red }]]
    assert_equal [["ab ", style]], runs(label(spans), 3, 3, 0)
    assert_equal [["c", style], ["d", style(fg: :red)], [" ", style]], runs(label(spans), 3, 3, 1)
    assert_equal [[" ab c", style], ["d ef", style(fg: :red)]], runs(label(spans, align: :right), 9)
    assert_equal [["ab c", style], ["d\u2026", style(fg: :red)]], runs(label(spans, wrap: :ellipsis), 6)
    assert_equal [["ab\u2026", style], ["ef", style(fg: :red)]], runs(label(spans, wrap: :middle), 5)
    assert_equal [["ab c", style], ["d", style(fg: :red)]], runs(label(spans, wrap: false), 5)
  end

  test "a cluster made of two spans looks as it starts" do
    node = label([["e", { fg: :red }], ["\u0301x", { fg: :blue }]])
    assert_equal [["e\u0301", style(fg: :red)], ["x", style(fg: :blue)]], runs(node, 2)
  end

  test "a label keeps the spans it was made with, and leaves the array alone" do
    colour = +"#ff0000"
    text = +"ab"
    look = { fg: colour }
    spans = [[text, look].freeze, "c"].freeze
    node = label(spans)
    colour.replace("#00ff00")
    text << "z"
    look[:bold] = true
    assert_equal [["ab", style(fg: "#ff0000")], ["c", style]], runs(node, 3)

    mine = ["a"]
    node = label(mine)
    mine << "b"
    assert_equal ["a"], lines(node, 2, 1)
  end

  test "nil in a span's style is not given, and a link is cleaned" do
    assert_equal [["a", style(fg: :red)]], runs(label([["a", { fg: nil }]], fg: :red), 1)
    assert_equal [["a", style(link: "http://x")]], runs(label([["a", { link: "http://\ex" }]]), 1)
  end
end
