# frozen_string_literal: true

require "test_helper"
require "io/console"
require "io/wait"
require "pty"
require "rbconfig"
require "shellwords"
require "tmpdir"

# Runs real apps on a real pseudo terminal.
class IntegrationTest < Test::Unit::TestCase
  ROOT = File.expand_path("../..", __dir__)
  LEAVE = "\e[?1049l"

  # Starts `command` and then reports the terminal mode it left behind.
  def session(*command)
    script = "stty rows 10 cols 40; #{command.shelljoin}; echo \"status=$?\"; stty -a"
    PTY.spawn("sh", "-c", script, chdir: ROOT) do |reader, writer, pid|
      @reader = reader
      @seen = +""
      yield writer
    ensure
      stop(pid)
    end
  end

  # Reads one more chunk; false at the end of output or after `seconds`.
  def receive(seconds)
    return false unless @reader.wait_readable(seconds)

    @seen << @reader.readpartial(4096).force_encoding(Encoding::UTF_8)
    true
  rescue EOFError, Errno::EIO
    false
  end

  # An exiting process waits for its terminal output to be read, so drain first.
  def stop(pid)
    nil while receive(1)
    Process.kill(:KILL, pid) unless Process.wait(pid, Process::WNOHANG)
    Process.wait(pid)
  rescue Errno::ESRCH, Errno::ECHILD
    # Already gone.
  end

  def expect(pattern)
    until (match = @seen.match(pattern))
      flunk "no #{pattern.inspect} in #{@seen.inspect}" unless receive(5)
    end
    @seen = match.post_match
    match
  end

  def assert_restored(status:)
    expect(/status=#{status}/)
    nil while receive(1)
    assert_match(/(?<![-\w])icanon\b/, @seen)
    assert_match(/(?<![-\w])echo\b/, @seen)
  end

  def wait_until(seconds = 5)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
    until yield
      flunk "gave up after #{seconds} seconds" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.02
    end
  end

  # `group` is a file holding the id of a process group the test may leave behind.
  def kill_group(group)
    Process.kill(:KILL, -Integer(File.read(group))) if File.exist?(group)
  rescue Errno::ESRCH, Errno::EPERM
    # Already gone.
  end

  test "the counter draws, reacts to keys, quits and restores the terminal" do
    session(RbConfig.ruby, "-w", "examples/counter.rb") do |writer|
      expect(/\e\[\?1049h/)
      expect(/Counter.*q to quit/m)
      writer.write("+")
      expect(/\e\[\d+;\d+H\e\[[\d;]*m1/)
      writer.write("q")
      expect(Regexp.new(Regexp.escape(LEAVE)))
      assert_restored(status: 0)
    end
  end

  test "the terminal is restored when a handler raises" do
    app = 'Kudamono.run { on("x") { raise "boom" }; view { label "ready" } }'
    session(RbConfig.ruby, "-Ilib", "-rkudamono", "-e", app) do |writer|
      expect(/ready/)
      writer.write("x")
      expect(Regexp.new(Regexp.escape(LEAVE)))
      expect(/boom/)
      assert_restored(status: 1)
    end
  end

  test "a post from another thread is drawn though no key is pressed" do
    app = <<~RUBY
      Kudamono.run do
        state note: "ready"
        on("g") do
          Thread.new do
            sleep 0.3 # so that the app is back waiting for input
            post { state.note = "posted" }
          end
        end
        view { label state.note }
      end
    RUBY
    session(RbConfig.ruby, "-w", "-Ilib", "-rkudamono", "-e", app) do |writer|
      expect(/ready/)
      writer.write("g")
      expect(/posted/)
      writer.write("\x03")
      assert_restored(status: 0)
    end
  end

  test "a TERM trap can post quit, which restores the terminal" do
    app = <<~RUBY
      app = Kudamono.app { view { label "pid=\#{Process.pid}." } }.new
      Signal.trap("TERM") { app.post { quit } }
      app.run
    RUBY
    session(RbConfig.ruby, "-w", "-Ilib", "-rkudamono", "-e", app) do
      pid = expect(/pid=(\d+)\./)[1].to_i
      Process.kill(:TERM, pid)
      expect(Regexp.new(Regexp.escape(LEAVE)))
      assert_restored(status: 0)
    end
  end

  test "a paste reaches on(:paste) instead of pressing keys, and is turned off on quit" do
    app = <<~RUBY
      Kudamono.run do
        state note: "ready"
        on("q") { quit }
        on(:paste) { |text| state.note = "pasted-\#{text}." }
        view { label state.note }
      end
    RUBY
    session(RbConfig.ruby, "-w", "-Ilib", "-rkudamono", "-e", app) do |writer|
      expect(/\e\[\?2004h.*ready/m)
      writer.write("\e[200~quit\e[201~")
      expect(/pasted-quit\./)
      writer.write("q")
      expect(Regexp.new(Regexp.escape("\e[?2004l")))
      assert_restored(status: 0)
    end
  end

  test "the output example paints everything again on ctrl+l" do
    command = ["sh", "-c", "echo hello; sleep 1000"]
    session(RbConfig.ruby, "-w", "examples/output.rb", *command) do |writer|
      expect(/hello/)
      writer.write("\f")
      expect(/\e\[2J.*hello/m)
      writer.write("q")
      assert_restored(status: 0)
    end
  end

  test "quitting the output example stops a child that outlived the command" do
    # The command exits at once; the child keeps its output open until a TERM.
    # It ignores PIPE: dash reports its killed `sleep` to the closed output.
    command = <<~SH
      echo $$ >"$1/group"
      (
        trap '' PIPE
        trap 'echo >"$1/stopped"; exit' TERM
        while kill -0 $$ 2>/dev/null; do sleep 0.05; done
        echo orphaned
        while :; do sleep 0.05; done
      ) &
    SH
    Dir.mktmpdir do |dir|
      stopped = File.join(dir, "stopped")
      session(RbConfig.ruby, "-w", "examples/output.rb", "sh", "-c", command, "sh", dir) do |writer|
        expect(/orphaned/)
        writer.write("q")
        assert_restored(status: 0)
        wait_until { File.exist?(stopped) }
      end
    ensure
      kill_group(File.join(dir, "group")) unless File.exist?(File.join(dir, "stopped"))
    end
  end


  test "an app that ran another goes back to its screen and paints all of it" do
    app = <<~RUBY
      inner = Kudamono.app { on("q") { quit }; view { label "inner" } }
      Kudamono.run do
        on("e") { inner.run }
        on("q") { quit }
        view { label "outer" }
      end
    RUBY
    session(RbConfig.ruby, "-w", "-Ilib", "-rkudamono", "-e", app) do |writer|
      expect(/outer/)
      writer.write("e")
      expect(/inner/)
      writer.write("q")
      expect(/\e\[\?1049l.*\e\[\?1049h\e\[\?25l\e\[\?2004h.*\e\[2J.*outer/m)
      writer.write("q")
      assert_restored(status: 0)
    end
  end
end
