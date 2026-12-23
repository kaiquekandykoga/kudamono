# frozen_string_literal: true

require "widget_helper"
require "uri"

class LinkTest < WidgetTestCase
  S = Kudamono::Style
  OPEN = "\e]8;;https://example.com\e\\"
  CLOSE = "\e]8;;\e\\"

  def linked(**more) = S.new(link: "https://example.com", **more)

  test "a link is not part of the style's SGR sequence" do
    assert_equal "\e[0;1m", linked(bold: true).to_s
    assert_equal "https://example.com", linked.link
  end

  test "nil, false and an empty string mean no link" do
    [nil, false, "", "\e\a"].each { |link| assert_nil S.new(link: link).link, link.inspect }
    assert_equal S.new, S.new(link: "")
  end

  test "a link is converted with to_s, without controls, spaces and non-ASCII encoded" do
    assert_equal "https://example.com/a", S.new(link: URI("https://example.com/a")).link
    dirty = "http://x/a b\e\\\a\u0000\u007F\u009C\u009Bé%20"
    assert_equal "http://x/a%20b\\%C3%A9%20", S.new(link: dirty).link
    assert_equal "http://x/%C3%A9", S.new(link: "http://x/é".b).link
    assert_equal "http://x/%C3%A9", S.new(link: "http://x/é".b.force_encoding("US-ASCII")).link
    assert_equal "http://x/a", S.new(link: "http://x/a".dup.force_encoding("UTF-7")).link
    assert_equal "http://x/%C3%A9", S.new(link: "http://x/é".encode("UTF-16LE")).link
  end

  test "a link opens before its cells and closes before a cell without one" do
    canvas = Kudamono::Canvas.new(4, 1)
    canvas.write(0, 0, "ab", linked)
    assert_equal "\e[0m\e[2J\e[1;1H#{OPEN}\e[0mab#{CLOSE}\e[0m  \e[0m", canvas.diff(nil)
  end

  test "a link is written once for its cells, and closed at the end of the output" do
    canvas = Kudamono::Canvas.new(2, 2)
    canvas.write(0, 0, "a", linked(bold: true))
    canvas.write(1, 0, "b", linked)
    canvas.write(0, 1, "cd", linked)
    out = canvas.diff(nil)
    assert_equal 1, out.scan(OPEN).size
    assert out.end_with?("cd#{CLOSE}\e[0m"), out.inspect
  end

  test "a changed link repaints its cells" do
    before = Kudamono::Canvas.new(1, 1)
    before.write(0, 0, "a", linked)
    after = Kudamono::Canvas.new(1, 1)
    after.write(0, 0, "a", S.new(link: "https://other"))
    assert_equal "\e[1;1H\e]8;;https://other\e\\\e[0ma#{CLOSE}\e[0m", after.diff(before)
  end

  test "the blanks that fill a widget's area carry no link" do
    out = paint(label("a", bg: :red, link: "https://example.com"), 3, 1).diff(nil)
    assert_include out, "#{OPEN}\e[0;41ma#{CLOSE}\e[0;41m  "
  end

  test "every widget takes a link" do
    box = tree(W::Vertical.new(border: :single, link: "https://example.com"))
    assert_include paint(box, 3, 2).diff(nil), OPEN
    button = W::Button.new("go", key: :go, on_press: -> {}, link: "https://example.com")
    assert_include paint(button, 6, 1).diff(nil), OPEN
  end
end
