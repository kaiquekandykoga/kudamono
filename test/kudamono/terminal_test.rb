# frozen_string_literal: true

require "test_helper"
require "io/console"
require "pty"
require "stringio"

class TerminalTest < Test::Unit::TestCase
  def setup
    @master, @slave = PTY.open
    @slave.winsize = [10, 40]
    @terminal = Kudamono::Terminal.new(input: @slave, output: @slave)
  end

  def teardown
    [@master, @slave].each { |io| io.close unless io.closed? }
  end

  def received
    out = +""
    out << @master.readpartial(4096) while @master.wait_readable(0.05)
    out
  end

  test "open enters raw alternate screen and restores it" do
    cooked = @slave.echo?
    @terminal.open { assert_false @slave.echo? }
    assert_equal cooked, @slave.echo?
    out = received
    assert_operator out.index("\e[?1049h"), :<, out.index("\e[?1049l")
    assert_include out, "\e[?25l"
    assert_include out, "\e[?25h"
  end

  test "open restores after an exception" do
    assert_raise(RuntimeError) { @terminal.open { raise "boom" } }
    assert_true @slave.echo?
    assert_include received, "\e[?1049l"
  end

  test "open needs a TTY" do
    terminal = Kudamono::Terminal.new(input: StringIO.new, output: StringIO.new)
    error = assert_raise(Kudamono::Error) { terminal.open { flunk } }
    assert_match(/terminal/, error.message)
  end

  test "size is width then height" do
    assert_equal [40, 10], @terminal.size
    @slave.winsize = [0, 0]
    assert_equal [80, 24], @terminal.size
  end

  test "read returns bytes, nil on timeout and :eof at the end" do
    reader, writer = IO.pipe
    terminal = Kudamono::Terminal.new(input: reader, output: StringIO.new)
    assert_nil terminal.read(0.01)
    writer << "ab"
    assert_equal "ab", terminal.read(1)
    writer.close
    assert_equal :eof, terminal.read(1)
    reader.close
  end

  test "write and title are sent, with the title cleaned" do
    output = StringIO.new
    terminal = Kudamono::Terminal.new(input: StringIO.new, output: output)
    terminal.write("x")
    terminal.title = "a\a\e]b\nc"
    assert_equal "x\e]0;a]b c\a", output.string
  end
end
