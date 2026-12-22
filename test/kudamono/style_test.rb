# frozen_string_literal: true

require "test_helper"

class StyleTest < Test::Unit::TestCase
  S = Kudamono::Style

  test "plain style only resets" do
    assert_equal "\e[0m", S.new.to_s
  end

  test "attributes and named colours become SGR codes" do
    assert_equal "\e[0;1;2;3;4;7m", S.new(bold: true, dim: true, italic: true, underline: true, reverse: true).to_s
    assert_equal "\e[0;31;104m", S.new(fg: :red, bg: :bright_blue).to_s
    assert_equal "\e[0;37;40m", S.new(fg: :white, bg: :black).to_s
  end

  test "256 and truecolour" do
    assert_equal "\e[0;38;5;200;48;5;0m", S.new(fg: 200, bg: 0).to_s
    assert_equal "\e[0;38;2;255;128;0m", S.new(fg: "#ff8000").to_s
  end

  test "unknown colours raise" do
    [:pink, 256, -1, "#fff", "red", 1.5].each do |colour|
      assert_raise(ArgumentError) { S.new(fg: colour) }
      assert_raise(ArgumentError) { S.new(bg: colour) }
    end
  end

  test "merge overrides only what the other style sets" do
    merged = S.new(fg: :red, bold: true).merge(S.new(bg: :blue))
    assert_equal S.new(fg: :red, bg: :blue, bold: true), merged
    assert_equal S.new(dim: true), S.new.merge(dim: true)
  end

  test "false means no colour, like nil" do
    assert_equal Kudamono::Style.new, Kudamono::Style.new(fg: false, bg: false)
    assert_nil Kudamono::Style.new(fg: false).fg
    assert_nil Kudamono::Style.new(bg: false).bg
  end

  test "a colour string may come in another encoding" do
    red = Kudamono::Style.new(fg: "#ff0000".encode("UTF-16LE"), bg: "#00ff00".b)
    assert_equal Kudamono::Style.new(fg: "#ff0000", bg: "#00ff00").to_s, red.to_s
  end

  test "a colour string that is not text is an unknown colour" do
    ["\xFF", "#ff000\xFF", "#ff0000".dup.force_encoding(Encoding::UTF_7)].each do |colour|
      error = assert_raise(ArgumentError, colour.inspect) { Kudamono::Style.new(fg: colour) }
      assert_match(/\Aunknown colour/, error.message)
    end
  end
end
