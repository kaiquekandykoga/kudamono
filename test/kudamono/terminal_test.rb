# frozen_string_literal: true

require "test_helper"
require "fcntl"
require "io/console"
require "io/wait"
require "pty"
require "rbconfig"
require "stringio"

class TerminalTest < Test::Unit::TestCase
  def setup
    @master, @slave = PTY.open
    @slave.winsize = [10, 40]
    # Without the developer's own TERM, which would change what is written.
    @terminal = Kudamono::Terminal.new(input: @slave, output: @slave, env: {})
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

  test "read returns :wake after wake was called" do
    @terminal.open do
      @terminal.wake
      assert_equal :wake, @terminal.read(5)
    end
  end

  test "read returns the bytes when a wake-up came too" do
    @terminal.open do
      @terminal.wake
      @master << "a"
      @slave.wait_readable(5)
      assert_equal "a", @terminal.read(5)
    end
  end

  test "a wake-up is reported once, however often wake was called and even beside bytes" do
    @terminal.open do
      3.times { @terminal.wake }
      assert_equal :wake, @terminal.read(5)
      assert_nil @terminal.read(0)

      @terminal.wake
      @master << "a"
      @slave.wait_readable(5)
      assert_equal "a", @terminal.read(5)
      assert_nil @terminal.read(0)
    end
  end

  test "any number of wake calls with nobody reading neither block nor raise" do
    @terminal.open do
      assert_nothing_raised { 100_000.times { @terminal.wake } }
      assert_equal :wake, @terminal.read(5)
      assert_nil @terminal.read(0)
    end
  end

  test "wake does nothing before open" do
    assert_nil @terminal.wake
    assert_nil @terminal.read(0)
  end

  test "the wake-up pipe is closed when open ends, and wake then does nothing" do
    pipe = nil
    grab = -> { pipe = %i[@wakes @waker].map { |name| @terminal.instance_variable_get(name) } }

    @terminal.open do
      grab.call
      @terminal.wake
    end
    assert_true pipe.all?(&:closed?)
    assert_nil @terminal.wake
    assert_nil @terminal.read(0)

    assert_raise(RuntimeError) do
      @terminal.open do
        grab.call
        raise "boom"
      end
    end
    assert_true pipe.all?(&:closed?)
    assert_nil @terminal.wake
    assert_nil @terminal.read(0)
  end

  # Another thread can take the pipe just before `open` closes it.
  test "waking a pipe that has just been closed does nothing" do
    [IOError, Errno::EPIPE].each do |error|
      waker = Object.new
      waker.define_singleton_method(:write_nonblock) { |*, **| raise error }
      @terminal.instance_variable_set(:@waker, waker)
      assert_nil @terminal.wake
    end
  end

  test "open turns bracketed paste on and off again" do
    @terminal.open { nil }
    out = received
    assert_operator out.index("\e[?2004h"), :<, out.index("\e[?2004l")
  end

  test "bracketed paste is turned off after an exception" do
    assert_raise(RuntimeError) { @terminal.open { raise "boom" } }
    assert_include received, "\e[?2004l"
  end

  # The flag belongs to the open file, which the shell and later programs share.
  test "reading does not leave the input non-blocking" do
    @terminal.open do
      @master << "a"
      assert_equal "a", @terminal.read(5)
      assert_equal 0, @slave.fcntl(Fcntl::F_GETFL) & File::NONBLOCK
    end
  end

  test "writing to a terminal that is gone does nothing" do
    @master.close
    assert_nothing_raised { @terminal.write("x") }
    assert_nothing_raised { @terminal.title = "x" }
  end

  test "writing reports any other error" do
    output = Object.new
    output.define_singleton_method(:write) { |_| raise Errno::EPIPE }
    terminal = Kudamono::Terminal.new(input: StringIO.new, output: output)
    assert_raise(Errno::EPIPE) { terminal.write("x") }
  end

  # Linux refuses every ioctl on a hung-up terminal, which macOS does not, so it is faked.
  def hung_up(raw: ->(block) { block.call })
    io = Object.new
    io.define_singleton_method(:tty?) { true }
    io.define_singleton_method(:winsize) { raise Errno::EIO }
    io.define_singleton_method(:raw) { |&block| raw.call(block) }
    io.define_singleton_method(:write) { |_| raise Errno::EIO }
    io.define_singleton_method(:flush) { nil }
    Kudamono::Terminal.new(input: io, output: io)
  end

  test "a terminal that is gone has the fallback size" do
    assert_equal [80, 24], hung_up.size
  end

  test "open ends quietly when raw mode cannot be left on a terminal that is gone" do
    raw = lambda do |block|
      block.call
      raise Errno::EIO
    end
    assert_equal :done, hung_up(raw: raw).open { :done }
  end

  test "open still reports an error of its block, and one from entering raw mode" do
    assert_raise(Errno::EIO) { hung_up.open { raise Errno::EIO } }
    assert_raise(Errno::EIO) { hung_up(raw: ->(_) { raise Errno::EIO }).open { flunk } }
  end


  test "resume goes back to the mode of open, without saving the title again" do
    @terminal.open do
      received
      @terminal.resume
      assert_equal "\e[?1049h\e[?25l\e[?2004h", received
    end
  end

  test "each dimension a terminal does not report has its own fallback" do
    @slave.winsize = [10, 0]
    assert_equal [80, 10], @terminal.size
    @slave.winsize = [0, 40]
    assert_equal [40, 24], @terminal.size
  end

  test "writes UTF-8 bytes whatever encoding the output has, and leaves it that" do
    text = "é あ \e[0m"
    %w[shift_jis iso-8859-1 utf-16le utf-16 iso-2022-jp].each do |name|
      reader, writer = IO.pipe
      writer.set_encoding(name)
      writer.write_nonblock("<")
      Kudamono::Terminal.new(input: StringIO.new, output: writer).write(text)
      assert_equal Encoding.find(name), writer.external_encoding, name
      writer.close
      assert_equal "<#{text}".b, reader.binmode.read, name
      reader.close
    end
  end

  GONE = [Errno::EIO, Errno::ENOTTY, Errno::ENXIO, Errno::EBADF].freeze

  # A raw mode that runs the block and then fails with `error` on the way out.
  def failing_to_leave(error)
    lambda do |block|
      block.call
    ensure
      raise error
    end
  end

  test "a terminal that was revoked has the fallback size" do
    GONE.each do |error|
      io = Object.new
      io.define_singleton_method(:winsize) { raise error }
      assert_equal [80, 24], Kudamono::Terminal.new(input: io, output: io).size, error.name
    end
  end

  test "open ends quietly whichever way leaving raw mode fails on a gone terminal" do
    GONE.each do |error|
      assert_equal :done, hung_up(raw: failing_to_leave(error)).open { :done }, error.name
    end
  end

  test "the block's own error comes out when leaving raw mode fails too" do
    GONE.each do |error|
      raised = assert_raise(SignalException, error.name) do
        hung_up(raw: failing_to_leave(error)).open { raise SignalException, "HUP" }
      end
      assert_equal "SIGHUP", raised.message
    end
  end

  # FreeBSD raises ENXIO, not EIO, once the other side of the terminal is closed.
  test "writing does nothing whichever way a gone terminal fails" do
    GONE.each do |error|
      io = Object.new
      io.define_singleton_method(:write) { |_| raise error }
      assert_nothing_raised(error.name) { Kudamono::Terminal.new(input: io, output: io).write("x") }
    end
  end

  test "read returns :eof whichever way a gone terminal fails" do
    GONE.each do |error|
      reader, writer = IO.pipe
      writer << "x"
      reader.define_singleton_method(:readpartial) { |*| raise error }
      assert_equal :eof, Kudamono::Terminal.new(input: reader, output: StringIO.new).read(1), error.name
      [reader, writer].each(&:close)
    end
  end

  test "reclaim puts the terminal back into raw mode" do
    @terminal.open do
      @slave.cooked!
      assert_true @slave.echo?
      @terminal.reclaim
      assert_false @slave.echo?
    end
    assert_true @slave.echo?
  end

  test "reclaim does nothing when the terminal is gone" do
    GONE.each do |error|
      io = Object.new
      io.define_singleton_method(:raw!) { raise error }
      assert_nothing_raised { Kudamono::Terminal.new(input: io, output: io).reclaim }
    end
  end

  test "leaving clears the bottom row first, for terminals without an alternate screen" do
    @terminal.open { nil }
    assert_include received, "\e[999;1H\e[K\e[?1049l"
  end

  test "an inline run has no alternate screen, and erases its region on leaving" do
    @terminal.open(inline: true) do
      assert_equal "\e[22;0t\e[?25l\e[?2004h", received
      @terminal.resume
      assert_equal "\e[?25l\e[?2004h", received
    end
    assert_equal "\e[?2026l\e[0m\e[?7h\r\e[J\e[?2004l\e[?25h\e[23;0t", received
  end

  test "leaving ends synchronized output" do
    @terminal.open { nil }
    assert_include received, "\e[?2026l"
  end

  test "colours come from the environment" do
    { {} => 256, { "TERM" => "xterm-256color" } => 256,
      { "COLORTERM" => "TrueColor" } => :full, { "COLORTERM" => "24BIT" } => :full,
      { "COLORTERM" => "yes" } => 256, { "WT_SESSION" => "1" } => :full,
      { "NO_COLOR" => "1", "COLORTERM" => "truecolor" } => :none, { "NO_COLOR" => "" } => 256 }.each do |env, colours|
      assert_equal colours, Kudamono::Terminal.new(env: env).colours, env.inspect
    end
    %w[xterm-direct foo-truecolor xterm-kitty xterm-ghostty alacritty wezterm foot foot-extra rio
       xterm-rio].each do |term|
      assert_equal :full, Kudamono::Terminal.new(env: { "TERM" => term }).colours, term
    end
    %w[footnote xterm-riot vario].each do |term|
      assert_equal 256, Kudamono::Terminal.new(env: { "TERM" => term }).colours, term
    end
    assert_equal :none, Kudamono::Terminal.new(env: { "TERM" => "foot", "NO_COLOR" => "1" }).colours
  end

  test "styles of underlines are known to work only in some terminals" do
    [{ "TERM" => "xterm-kitty" }, { "TERM" => "xterm-ghostty" }, { "TERM" => "foot" }, { "TERM" => "alacritty" },
     { "TERM" => "wezterm" }, { "TERM_PROGRAM" => "iTerm.app" }, { "TERM_PROGRAM" => "vscode" },
     { "TERM_PROGRAM" => "WezTerm" }, { "VTE_VERSION" => "7600" }, { "WT_SESSION" => "1" }].each do |env|
      assert_true Kudamono::Terminal.new(env: env).underlines?, env.inspect
    end
    [{}, { "TERM" => "xterm-256color" }, { "TERM" => "linux" }, { "VTE_VERSION" => "" },
     { "TERM" => "xterm-kitty", "TMUX" => "x" }, { "VTE_VERSION" => "7600", "STY" => "x" },
     { "TERM" => "screen", "WT_SESSION" => "1" }, { "TERM" => "tmux-256color", "TERM_PROGRAM" => "vscode" }]
      .each do |env|
      assert_false Kudamono::Terminal.new(env: env).underlines?, env.inspect
    end
  end

  test "a window id of kitty or alacritty says underlines have styles, but not inside a multiplexer" do
    %w[KITTY_WINDOW_ID ALACRITTY_WINDOW_ID].each do |name|
      env = { "TERM" => "xterm-256color", name => "1" }
      assert_true Kudamono::Terminal.new(env: env).underlines?, name
      assert_false Kudamono::Terminal.new(env: env.merge("STY" => "x")).underlines?, name
      assert_false Kudamono::Terminal.new(env: env.merge(name => "")).underlines?, name
    end
  end

  test "leave_screen goes back to the main screen" do
    @terminal.open do
      received
      @terminal.leave_screen
      assert_equal "\e[?1049l", received
    end
  end

  test "suspend leaves the terminal as it was before open, and takes it back" do
    @terminal.open do
      received
      result = @terminal.suspend do
        assert_true @slave.echo?
        assert_equal "\e[?2026l\e[0m\e[?2004l\e[?25h\e[999;1H\e[K\e[?1049l\e[23;0t", received
        :done
      end
      assert_equal :done, result
      assert_false @slave.echo?
      assert_equal "\e[22;0t#{Kudamono::Terminal::MODE}", received
    end
  end

  test "suspend takes the terminal back after an exception" do
    @terminal.open(inline: true) do
      received
      assert_raise(RuntimeError) { @terminal.suspend { raise "boom" } }
      assert_false @slave.echo?
      assert_equal "\e[?2026l\e[0m\e[?7h\r\e[J\e[?2004l\e[?25h\e[23;0t\e[22;0t\e[?25l\e[?2004h", received
    end
  end

  # In a child, as a signal that gets through would end the whole suite. It starts
  # from Ruby's own handlers, which a shell may have set to be ignored.
  def in_child
    reader, writer = IO.pipe
    child = fork do
      reader.close
      %i[INT QUIT].each { |signal| Signal.trap(signal, "DEFAULT") }
      writer << yield.inspect
      writer.close
      exit!
    end
    writer.close
    result = reader.read
    Process.wait(child)
    result
  ensure
    reader&.close
  end

  # What a key such as Ctrl+C sends to every process of the foreground group.
  def interrupt_self(signal)
    Process.kill(signal, Process.pid)
    sleep 0.05
    :alive
  rescue Interrupt, SignalException => e
    e.class
  end

  test "Ctrl+C and Ctrl+\\ for a program run while suspended leave the app alone" do
    result = in_child do
      @terminal.open do
        @terminal.suspend { [interrupt_self(:INT), interrupt_self(:QUIT)] }
      end
    end
    assert_equal "[:alive, :alive]", result
  end

  test "suspend puts the handlers back, also after an exception" do
    result = in_child do
      @terminal.open do
        during = nil
        begin
          @terminal.suspend do
            # A handler rather than "IGNORE", which programs would inherit.
            during = Signal.trap(:INT, "DEFAULT")
            Signal.trap(:INT, during)
            raise "boom"
          end
        rescue RuntimeError
          [during.class, Signal.trap(:INT, "DEFAULT"), Signal.trap(:QUIT, "DEFAULT")]
        end
      end
    end
    assert_equal '[Proc, "DEFAULT", "DEFAULT"]', result
  end

  test "suspend leaves a handler of the app's own, and an ignored signal, in place" do
    result = in_child do
      heard = []
      own = proc { heard << :int }
      Signal.trap(:INT, &own)
      Signal.trap(:QUIT, "IGNORE")
      during = @terminal.open do
        @terminal.suspend do
          interrupt_self(:INT)
          Signal.trap(:QUIT, "IGNORE")
        end
      end
      [heard, during, Signal.trap(:INT, "DEFAULT") == own, Signal.trap(:QUIT, "DEFAULT")]
    end
    assert_equal '[[:int], "IGNORE", true, "IGNORE"]', result
  end

  test "suspending twice over, or a run that ends within, writes nothing more" do
    @terminal.open do
      @terminal.suspend do
        received
        @terminal.suspend { nil }
        @terminal.resume
        @terminal.leave_screen
        assert_equal "", received
        assert_true @slave.echo?
      end
    end
  end

  test "a run inside another gives back the mode from before the first one" do
    @terminal.open do
      inner = Kudamono::Terminal.new(input: @slave, output: @slave)
      inner.open { inner.suspend { assert_true @slave.echo? } }
      assert_false @slave.echo?
    end
  end

  # In a process group of its own, as TSTP to the group of the test run would stop
  # whatever runs the suite. It is not the session leader's, so TSTP is still sent.
  test "stop_job goes on by itself when the job can't be stopped" do
    result = in_child do
      Process.setpgid(0, 0)
      heard = false
      Signal.trap(:TSTP) { heard = true }
      @terminal.stop_job
      sent = heard
      Signal.trap(:TSTP, "IGNORE")
      @terminal.stop_job
      [sent, :on]
    end
    assert_equal "[true, :on]", result
  end

  # A caught TSTP is delivered on every system, also where the default stop is ignored.
  test "stop_job sends nothing from the process group of the session leader" do
    app = <<~'RUBY'
      heard = false
      Signal.trap(:TSTP) { heard = true }
      own = proc {}
      Signal.trap(:CONT, &own)
      Kudamono::Terminal.new.stop_job
      sleep 0.1
      puts "heard=#{heard} kept=#{Signal.trap(:CONT, "DEFAULT") == own}."
    RUBY
    lib = File.expand_path("../../lib", __dir__)
    PTY.spawn(RbConfig.ruby, "-I#{lib}", "-rkudamono", "-e", app) do |reader, _, pid|
      out = +""
      out << reader.readpartial(4096) while !out.include?(".\r\n") && reader.wait_readable(5)
      assert_equal "heard=false kept=true.\r\n", out
    ensure
      Process.kill(:KILL, pid)
      Process.wait(pid)
    end
  end

  test "a run with a mouse reports clicks until it ends" do
    @terminal.open(mouse: true) do
      assert_equal "\e[22;0t#{Kudamono::Terminal::MODE}\e[?1000h\e[?1006h\e[?1002h", received
      @terminal.resume
      assert_include received, "\e[?1000h\e[?1006h"
      @terminal.suspend { assert_include received, "\e[?1006l\e[?1000l" }
      assert_include received, "\e[?1000h\e[?1006h"
      @terminal.mouse_off
      assert_equal "\e[?1002l\e[?1006l\e[?1000l", received
    end
    assert_include received, "\e[?1002l\e[?1006l\e[?1000l"
  end

  test "a run that follows the mouse has all motion reported until it ends" do
    @terminal.open(mouse: :hover) do
      assert_include received, "\e[?1000h\e[?1006h\e[?1002h\e[?1003h"
      @terminal.mouse_off
      assert_equal "\e[?1003l\e[?1002l\e[?1006l\e[?1000l", received
      @terminal.resume
      assert_include received, "\e[?1003h"
    end
    assert_include received, "\e[?1003l\e[?1002l"
  end

  test "a run with a mouse does not ask for all motion" do
    @terminal.open(mouse: true) { nil }
    assert_not_include received, "1003"
  end

  test "a run without a mouse says nothing about it" do
    @terminal.open { nil }
    assert_not_match(/\?100[0236]/, received)
  end

  def keyboard_terminal(env = { "TERM" => "xterm-kitty" })
    Kudamono::Terminal.new(input: @slave, output: @slave, env: env)
  end

  test "the keyboard protocol is asked for only of terminals known to have it" do
    known = [
      *%w[xterm-kitty xterm-ghostty foot foot-extra alacritty wezterm rio].map { |term| { "TERM" => term } },
      *%w[ghostty WezTerm iTerm.app WarpTerminal wezterm].map { |name| { "TERM_PROGRAM" => name } },
      { "TERM" => "xterm-256color", "KITTY_WINDOW_ID" => "1" },
      { "TERM" => "xterm-256color", "TERM_PROGRAM" => "rio" },
      { "TERM" => "xterm-256color", "ALACRITTY_WINDOW_ID" => "94" }
    ]
    known.each { |env| assert_true keyboard_terminal(env).keyboard?, env.inspect }

    others = [{}, { "TERM" => "xterm-256color" }, { "TERM" => "st-256color" }, { "TERM" => "linux" },
              { "TERM" => "footnote" }, { "TERM_PROGRAM" => "Apple_Terminal" }, { "KITTY_WINDOW_ID" => "" },
              { "ALACRITTY_WINDOW_ID" => "" }]
    others.each { |env| assert_false keyboard_terminal(env).keyboard?, env.inspect }
  end

  # A multiplexer is then the terminal, whatever it has from the one around it.
  test "the keyboard protocol is not asked for inside tmux or screen" do
    [{ "TMUX" => "/tmp/tmux" }, { "STY" => "1.pts" }, { "TERM" => "tmux-256color" },
     { "TERM" => "screen" }].each do |inside|
      env = { "TERM_PROGRAM" => "ghostty", "KITTY_WINDOW_ID" => "1", "ALACRITTY_WINDOW_ID" => "94" }.merge(inside)
      assert_false keyboard_terminal(env).keyboard?, inside.inspect
    end
    assert_true keyboard_terminal({ "TERM" => "foot", "TMUX" => "" }).keyboard?
  end

  test "the protocol is pushed on the alternate screen, and popped before leaving it" do
    terminal = keyboard_terminal
    terminal.open do
      assert_equal "\e[22;0t#{Kudamono::Terminal::MODE}\e[>5u", received
    end
    assert_equal "\e[?2026l\e[0m\e[<u\e[?2004l\e[?25h\e[999;1H\e[K\e[?1049l\e[23;0t", received
  end

  test "the protocol also asks for the key of the base layout, so that Ctrl works in any" do
    assert_include Kudamono::Terminal.mode(keyboard: true, push: true), "\e[>5u"
    assert_include Kudamono::Terminal.mode(keyboard: true), "\e[=5u"
  end

  test "writing the mode again sets the protocol rather than pushing it" do
    terminal = keyboard_terminal
    terminal.open do
      received
      assert_equal "#{Kudamono::Terminal::MODE}\e[=5u", terminal.mode
      terminal.resume
      assert_equal terminal.mode, received
    end
  end

  test "suspend pops the protocol and pushes it again" do
    terminal = keyboard_terminal
    terminal.open(inline: true) do
      received
      terminal.suspend { assert_include received, "\e[<u" }
      assert_equal "\e[22;0t\e[?25l\e[?2004h\e[>5u", received
    end
    assert_include received, "\e[<u"
  end

  test "a run that ends off the alternate screen pops the protocol from that one" do
    terminal = keyboard_terminal
    terminal.open do
      terminal.leave_screen
      received
    end
    assert_match(/\A\e\[\?1049h.*\e\[<u.*\e\[\?1049l/m, received)

    terminal.open do
      terminal.leave_screen
      terminal.resume
      received
    end
    assert_not_include received, "\e[?1049h"
  end

  test "inside tmux, modified keys are asked for, and turned off again" do
    [{ "TMUX" => "/tmp/tmux" }, { "TERM" => "tmux-256color" }].each do |env|
      terminal = keyboard_terminal(env)
      terminal.open do
        assert_equal "\e[22;0t#{Kudamono::Terminal::MODE}\e[>4;1m", received
        assert_false terminal.keyboard?
        terminal.resume
        assert_equal "#{Kudamono::Terminal::MODE}\e[>4;1m", received
        terminal.suspend { assert_include received, "\e[>4;0m" }
        assert_include received, "\e[>4;1m"
      end
      assert_include received, "\e[>4;0m"
    end
  end

  test "modified keys are not asked for in screen, or outside of a multiplexer" do
    [{ "TMUX" => "/tmp/tmux", "STY" => "1.pts" }, { "TERM" => "screen" }, { "TERM" => "xterm-256color" },
     { "TERM" => "xterm-kitty" }].each do |env|
      keyboard_terminal(env).open { nil }
      assert_not_include received, "\e[>4;", env.inspect
    end
  end

  def notification(env, text)
    terminal = keyboard_terminal(env)
    received_by = nil
    terminal.open do
      received
      terminal.notify(text)
      received_by = received
    end
    received_by
  end

  test "a notification is OSC 9 in terminals known to show it" do
    [*%w[iTerm.app ghostty WezTerm WarpTerminal].map { |name| { "TERM_PROGRAM" => name } },
     *%w[xterm-kitty xterm-ghostty wezterm foot foot-extra].map { |term| { "TERM" => term } }].each do |env|
      assert_equal "\e]9;done\a", notification(env, "done"), env.inspect
    end
  end

  test "elsewhere, and inside tmux or screen, a notification rings the bell" do
    [{}, { "TERM" => "xterm-256color" }, { "TERM_PROGRAM" => "Apple_Terminal" },
     { "TERM_PROGRAM" => "ghostty", "TMUX" => "/tmp/tmux" }, { "TERM" => "xterm-kitty", "STY" => "1" }].each do |env|
      assert_equal "\a", notification(env, "done"), env.inspect
    end
  end

  test "kitty known by its window id shows notifications, but not inside a multiplexer" do
    env = { "TERM" => "xterm-256color", "KITTY_WINDOW_ID" => "1" }
    assert_equal "\e]9;done\a", notification(env, "done")
    assert_equal "\a", notification(env.merge("TMUX" => "/tmp/tmux"), "done")
    assert_equal "\a", notification(env.merge("KITTY_WINDOW_ID" => ""), "done")
  end

  test "an empty notification is the bell, and a number is no command" do
    env = { "TERM_PROGRAM" => "ghostty" }
    assert_equal "\a", notification(env, "")
    assert_equal "\e]9; 4 files\a", notification(env, "4 files")
  end

  test "a run that wants focus reports turns them on, and off again, also while suspended" do
    terminal = keyboard_terminal({})
    terminal.open(focus: true) do
      assert_include received, "\e[?1004h"
      terminal.suspend { assert_include received, "\e[?1004l" }
      assert_include received, "\e[?1004h"
      terminal.resume
      assert_include received, "\e[?1004h"
    end
    assert_include received, "\e[?1004l"
  end

  test "a run that follows the colour scheme asks for reports, and stops them" do
    terminal = keyboard_terminal({})
    terminal.open(scheme: true) do
      assert_include received, "\e[?2031h"
      terminal.suspend { assert_include received, "\e[?2031l" }
      assert_include received, "\e[?2031h"
    end
    assert_include received, "\e[?2031l"
  end

  PROGRESSING = { "TERM_PROGRAM" => "ghostty" }.freeze

  def reported(env, *values)
    terminal = keyboard_terminal(env)
    received_by = nil
    terminal.open do
      received
      values.each { |value| terminal.progress = value }
      received_by = received
    end
    received
    received_by
  end

  test "progress is OSC 9;4, and only sent when it differs" do
    assert_equal "\e]9;4;1;25\a\e]9;4;3\a\e]9;4;0\a",
                 reported(PROGRESSING, nil, 0.25, 0.251, true, true, nil, nil)
  end

  test "progress is sent only where it is known to work" do
    [{ "WT_SESSION" => "1" }, { "ConEmuANSI" => "ON" }, { "TERM" => "xterm-ghostty" }, PROGRESSING,
     { "TERM_PROGRAM" => "iTerm.app", "TERM_PROGRAM_VERSION" => "3.6.6" },
     { "TERM_PROGRAM" => "iTerm.app", "TERM_PROGRAM_VERSION" => "3.10.0" }].each do |env|
      assert_equal "\e]9;4;3\a", reported(env, true), env.inspect
    end
    [{}, { "TERM" => "xterm-kitty" }, { "ConEmuANSI" => "OFF" }, { "TERM_PROGRAM" => "iTerm.app" },
     { "TERM_PROGRAM" => "iTerm.app", "TERM_PROGRAM_VERSION" => "3.6.5" },
     { "WT_SESSION" => "1", "TMUX" => "/tmp/tmux" }, { "TERM_PROGRAM" => "ghostty", "STY" => "1" }].each do |env|
      assert_equal "", reported(env, true), env.inspect
    end
  end

  test "progress shown is cleared while suspended and on leaving, and comes back" do
    terminal = keyboard_terminal(PROGRESSING)
    terminal.open do
      terminal.progress = 0.5
      received
      terminal.suspend { assert_include received, "\e]9;4;0\a" }
      assert_include received, "\e]9;4;1;50\a"
      terminal.resume
      assert_include received, "\e]9;4;1;50\a"
    end
    assert_include received, "\e]9;4;0\a"
  end

  test "nothing is cleared when no progress is shown" do
    terminal = keyboard_terminal(PROGRESSING)
    terminal.open do
      terminal.progress = 0.5
      terminal.progress = nil
      received
      terminal.suspend { nil }
    end
    assert_not_include received, "\e]9;4"
  end

  test "unmode clears the progress too" do
    assert_include Kudamono::Terminal.unmode(progress: true), "\e]9;4;0\a"
    assert_not_include Kudamono::Terminal.unmode, "\e]9;4"
  end

  QUESTION = "\e]11;?\e\\"
  ANSWER = "\e]11;rgb:ffff/ffff/ffff\e\\"

  def terminal_with(env) = Kudamono::Terminal.new(input: @slave, output: @slave, env: env)

  # What a later program would find typed into it.
  def left_in_input = @slave.wait_readable(0.1) ? @slave.raw { @slave.readpartial(4096) } : ""

  def seconds
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  end

  test "the background is asked for, but not of the Linux console or a dumb terminal" do
    @terminal.open { @terminal.ask_background }
    assert_include received, QUESTION
    %w[linux dumb].each do |term|
      terminal = terminal_with({ "TERM" => term })
      terminal.open { terminal.ask_background }
      assert_not_include received, QUESTION, term
    end
  end

  test "the background is not asked for while the terminal is lent out" do
    @terminal.open do
      @terminal.suspend do
        received
        @terminal.ask_background
        assert_not_include received, QUESTION
      end
      @terminal.ask_background
      assert_include received, QUESTION
    end
  end

  test "COLORFGBG says whether the background is light, and without it it is dark" do
    { nil => :dark, "" => :dark, "15;0" => :dark, "0;default;15" => :light, "0;7" => :light, "0;8" => :dark,
      "0;9" => :light, "0;6" => :dark, "0;16" => :dark, "0;default" => :dark }.each do |value, background|
      assert_equal background, terminal_with({ "COLORFGBG" => value }.compact).background, value.inspect
    end
  end

  test "leaving waits for an answer that is outstanding and discards it" do
    answer = nil
    @terminal.open do
      @terminal.ask_background
      answer = Thread.new do
        sleep 0.03
        @master.write(ANSWER)
      end
    end
    answer.join
    assert_equal "", left_in_input
  end

  test "so does lending the terminal to another program" do
    @terminal.open do
      @terminal.ask_background
      answer = Thread.new do
        sleep 0.03
        @master.write(ANSWER)
      end
      @terminal.suspend do
        answer.join
        assert_equal "", left_in_input
      end
      assert_operator seconds { @terminal.suspend { nil } }, :<, 0.05
    end
  end

  test "leaving does not wait without a question, after the answer, or long after asking" do
    assert_operator seconds { @terminal.open { nil } }, :<, 0.08
    answered = seconds do
      @terminal.open do
        @terminal.ask_background
        @terminal.background_answered
      end
    end
    assert_operator answered, :<, 0.08
    @terminal.open do
      @terminal.ask_background
      sleep 1
      assert_operator seconds { @terminal.suspend { nil } }, :<, 0.05
    end
  end

  test "leaving does not wait for a terminal that is gone" do
    assert_operator(seconds do
      @terminal.open do
        @terminal.ask_background
        @master.close
      end
    end, :<, 0.08)
  end
end
