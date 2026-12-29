# frozen_string_literal: true

require "test_helper"
require "screen_emulator"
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
    # Ctrl+C reaches this shell too, and dash would die of it before the report. A handler,
    # as programs would inherit an ignored signal.
    script = "trap : INT; stty rows 10 cols 40; #{command.shelljoin}; echo \"status=$?\"; stty -a"
    PTY.spawn("sh", "-c", script, chdir: ROOT) do |reader, writer, pid|
      @reader = reader
      @seen = +""
      @everything = +""
      yield writer
    ensure
      stop(pid)
    end
  end

  # Reads one more chunk; false at the end of output or after `seconds`.
  def receive(seconds)
    return false unless @reader.wait_readable(seconds)

    data = @reader.readpartial(4096).force_encoding(Encoding::UTF_8)
    @seen << data
    @everything << data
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

  # A read can end in the middle of a character, which nothing can be matched against.
  def expect(pattern)
    until @seen.valid_encoding? && (match = @seen.match(pattern))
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

  # Picks from the lines of stdin, if that is a pipe, and prints what was chosen.
  PICKER = <<~'RUBY'
    piped = $stdin.tty? ? "tty" : $stdin.read.split.join(",")
    app = Kudamono.run do
      state seen: ""
      on("q") { quit }
      on { |key| state.seen += key.to_s }
      view { label "piped=#{piped} seen=#{state.seen}." }
    end
    puts "chosen:#{piped}:#{app.state.seen}"
  RUBY

  def ruby(app) = [RbConfig.ruby, "-w", "-Ilib", "-rkudamono", "-e", app].shelljoin

  # Uses the picker once: a key arrives, and `result` shows after quitting.
  def pick(command, piped:, result:)
    session("sh", "-c", command) do |writer|
      expect(/piped=#{piped} seen=\./)
      writer.write("x")
      expect(/x\./)
      writer.write("q")
      expect(result)
      assert_restored(status: 0)
    end
  end

  test "stdin may be a pipe" do
    pick("printf 'a\\nb\\n' | #{ruby(PICKER)}", piped: "a,b", result: /chosen:a,b:x/)
  end

  test "stdout may be captured, and gets nothing of the interface" do
    command = "choice=$(#{ruby(PICKER)}); echo \"got=[$choice]\""
    pick(command, piped: "tty", result: /got=\[chosen:tty:x\]/)
  end

  test "stdin and stdout may both be pipes" do
    command = "choice=$(echo a | #{ruby(PICKER)}); echo \"got=[$choice]\""
    pick(command, piped: "a", result: /got=\[chosen:a:x\]/)
  end

  test "an app in a pipe can run again" do
    app = <<~'RUBY'
      app = Kudamono.app do
        state runs: 0
        on("q") { quit }
        view { label "run#{state.runs += 1}." }
      end.new
      2.times { app.run }
      puts "done"
    RUBY
    session("sh", "-c", "echo | #{ruby(app)} | cat") do |writer|
      expect(/run1\./)
      writer.write("q")
      expect(/run2\./)
      writer.write("q")
      expect(/done/)
      assert_restored(status: 0)
    end
  end

  test "without a controlling terminal a piped app says that it needs one" do
    # A session of its own has no controlling terminal.
    detach = "Process.setsid; exec(*ARGV)"
    app = [RbConfig.ruby, "-Ilib", "-rkudamono", "-e", 'Kudamono.run { view { label "x" } }']
    reader, writer = IO.pipe
    pid = Process.spawn(RbConfig.ruby, "-e", detach, "--", *app, chdir: ROOT, in: File::NULL, out: writer, err: writer)
    writer.close
    output = reader.read
    Process.wait(pid)
    assert_false $?.success?
    assert_match(/Kudamono::Error|needs an interactive terminal/, output)
    assert_not_include output, "\e["
  end

  THEMED = <<~'RUBY'
    Kudamono.run do
      theme :light, shade: :red
      theme :dark, shade: :blue
      on("q") { quit }
      view { label "shade", fg: :shade }
    end
  RUBY

  # Whatever terminal the tests are run from.
  def themed = ["env", "TERM=xterm", "COLORFGBG=", "NO_COLOR=", RbConfig.ruby, "-w", "-Ilib", "-rkudamono", "-e", THEMED]

  test "a themed app asks for the background and takes the colours of the answer" do
    session(*themed) do |writer|
      expect(/\e\]11;\?\e\\/)
      expect(/\e\[0;34mshade/)
      writer.write("\e]11;rgb:ffff/ffff/ffff\e\\")
      expect(/\e\[0;31mshade/)
      writer.write("q")
      assert_restored(status: 0)
    end
  end

  test "an answer that comes after the app has quit is not left to the shell" do
    # What is in the input once the app is gone.
    left = 'require "io/console"; STDIN.raw { p IO.select([STDIN], nil, nil, 0.2) && STDIN.readpartial(99) }'
    session("sh", "-c", "#{themed.shelljoin}; #{[RbConfig.ruby, "-e", left].shelljoin}") do |writer|
      expect(/shade/)
      writer.write("q")
      expect(Regexp.new(Regexp.escape(LEAVE)))
      writer.write("\e]11;rgb:ffff/ffff/ffff\e\\")
      expect(/nil\r?\n/)
      assert_restored(status: 0)
      assert_not_include @everything, "rgb:"
    end
  end

  # Reads a pipe in place of a terminal, to cut the output where the test wants it.
  def half_a_character
    IO.pipe do |reader, writer|
      @reader = reader
      @seen = +""
      @everything = +""
      writer.write("caf\xC3".b)
      receive(1)
      writer.write("\xA9 ready".b)
      yield
    end
  end

  test "output cut in the middle of a character is read on before it is matched" do
    half_a_character { assert_equal "caf\u00e9 ready", expect(/.*ready/)[0] }
  end

  test "output cut in the middle of a character is read on before it is put on a screen" do
    half_a_character { assert_equal ["caf\u00e9 ready"], await_screen("caf\u00e9 ready").lines }
  end

  # Reads until the screen, as the output so far leaves it, shows `rows`.
  def await_screen(*rows)
    loop do
      screen = ScreenEmulator.new(40, 10).feed(@everything) if @everything.valid_encoding?
      break screen if screen&.lines == rows

      flunk "#{screen&.lines.inspect} is not #{rows.inspect}" unless receive(5)
    end
  end

  # An app as high as the digit typed last.
  TALL = <<~'RUBY'
    Kudamono.run(inline: true) do
      title "Tall"
      state rows: 2
      on("q") { quit }
      on("x") { raise "boom" }
      on("1".."9") { |key| state.rows = key.to_i }
      view { state.rows.times { |i| label i.zero? ? "rows=#{state.rows}" : "row #{i}" } }
    end
    puts "after"
  RUBY

  def tall(rows) = ["rows=#{rows}", *(1...rows).map { |i| "row #{i}" }]

  test "an inline app draws below what is there and erases itself when it quits" do
    command = "for i in 1 2 3 4 5 6 7; do echo line$i; done; #{ruby(TALL)}"
    before = (1..7).map { |i| "line#{i}" }
    session("sh", "-c", command) do |writer|
      await_screen(*before, *tall(2))
      writer.write("6") # no room below, so the screen scrolls
      screen = await_screen(*before.drop(3), *tall(6))
      assert_equal before.take(3), screen.scrollback
      writer.write("3")
      await_screen(*before.drop(3), *tall(3))
      writer.write("5")
      await_screen(*before.drop(3), *tall(5))
      writer.write("q")
      expect(/status=0/)
      nil while receive(1)
      screen = ScreenEmulator.new(40, 10).feed(@everything.split("status=0").first)
      assert_equal [*before, "after"], screen.history
      assert_not_match(/\?1049|\e\[2J/, @everything)
    end
  end

  test "an inline app keeps what was printed without a newline" do
    app = 'print "Choose: "; Kudamono.run(inline: true) { on("q") { quit }; view { label "ready." } }'
    session("sh", "-c", ruby(app)) do |writer|
      await_screen("Choose:", "ready.")
      writer.write("q")
      assert_restored(status: 0)
    end
  end

  test "an inline region is erased when a handler raises" do
    session("sh", "-c", "echo before; #{ruby(TALL)}") do |writer|
      await_screen("before", *tall(2))
      writer.write("x")
      expect(/status=1/)
      nil while receive(1)
      screen = ScreenEmulator.new(40, 10).feed(@everything)
      assert_equal "before", screen.history[0]
      assert_match(/\A-e:\d+:in .*boom/, screen.history.drop(1).join)
      assert_restored_modes
    end
  end

  test "what an inline app says stays above it and after it has quit" do
    app = <<~'RUBY'
      Kudamono.run(inline: true) do
        state n: 0
        on("s") { say "said#{state.n += 1}", fg: :green }
        on("q") do
          say "done"
          quit
        end
        view { label "n=#{state.n}" }
      end
      puts "after"
    RUBY
    session("sh", "-c", "echo before; #{ruby(app)}") do |writer|
      await_screen("before", "n=0")
      writer.write("s")
      await_screen("before", "said1", "n=1")
      writer.write("q")
      expect(/status=0/)
      nil while receive(1)
      screen = ScreenEmulator.new(40, 10).feed(@everything.split("status=0").first)
      assert_equal %w[before said1 done after], screen.history
    end
  end

  def assert_restored_modes
    assert_match(/(?<![-\w])icanon\b/, @everything)
    assert_match(/(?<![-\w])echo\b/, @everything)
    assert_include @everything, "\e[?25h"
    assert_include @everything, "\e[23;0t"
  end

  test "an inline app follows the terminal to another size" do
    session("sh", "-c", "echo before; #{ruby(TALL)}") do |writer|
      await_screen("before", *tall(2))
      writer.write("9")
      await_screen("before", *tall(9))
      @seen.clear
      writer.winsize = [5, 40]
      # Room for five rows, the whole of the smaller screen.
      expect(/\e\[J(?:\r\n){4}\e\[4A.*\e\[\?2026l/m)
      writer.write("q")
      assert_restored(status: 0)
    end
  end

  # An app of the given kind that runs another on "e".
  def nesting(outer, inner)
    <<~RUBY
      inner = Kudamono.app { on("q") { quit }; view { label "inner" } }
      Kudamono.run(inline: #{outer}) do
        on("e") { inner.run(inline: #{inner}) }
        on("q") { quit }
        view { label "outer" }
      end
      puts "after"
    RUBY
  end

  [[true, true], [true, false], [false, true], [false, false]].each do |outer, inner|
    kinds = [outer, inner].map { |inline| inline ? "an inline" : "a full-screen" }
    test "#{kinds[0]} app runs #{kinds[1]} one and goes on" do
      session("sh", "-c", "echo before; #{ruby(nesting(outer, inner))}") do |writer|
        expect(/outer/)
        writer.write("e")
        expect(/inner/)
        writer.write("q")
        expect(/outer/)
        nil while receive(0.2)
        inline_shows = ScreenEmulator.new(40, 10).feed(@everything).lines
        assert_equal %w[before outer], inline_shows if outer && inner
        writer.write("q")
        expect(/status=0/)
        nil while receive(1)
        shown = ScreenEmulator.new(40, 10).feed(@everything.split("status=0").first).history
        assert_equal %w[before after], shown if outer && inner
        assert_restored_modes
      end
    end
  end

  # Runs an interactive shell, which has job control as `session` does not.
  def shell
    PTY.spawn({ "PS1" => "PROMPT> " }, "bash", "--norc", "--noprofile", "-i", chdir: ROOT) do |reader, writer, pid|
      @reader = reader
      @seen = +""
      @everything = +""
      writer.winsize = [10, 40]
      expect(/PROMPT> /)
      yield writer
    ensure
      Process.kill(:KILL, pid)
      stop(pid)
    end
  end

  STOPPABLE = <<~'RUBY'
    Kudamono.run(inline: ARGV.first == "inline") do
      state seen: ""
      on("q") { quit }
      on("v") do
        suspend { system("stty -a; echo given.") }
      end
      on { |key| state.seen += key.to_s }
      view { label "seen=#{state.seen}." }
    end
  RUBY

  def assert_cooked(writer)
    writer.write("stty -a; echo checked\n")
    mode = expect(/(.*)\r\nchecked\r\n.*PROMPT> /m)[1]
    assert_match(/(?<![-\w])icanon\b/, mode)
    assert_match(/(?<![-\w])echo\b/, mode)
  end

  { "a full-screen" => ["", /\e\[\?1049h.*\e\[2J.*seen=/m], "an inline" => [" inline", /\e\[J.*seen=/m] }.each do |kind, (arg, painted)|
    test "ctrl+z stops #{kind} app like any program, and fg brings it back" do
      shell do |writer|
        writer.write("#{ruby(STOPPABLE)} --#{arg}\n")
        expect(/seen=\./)
        writer.write("\x1A")
        expect(/\e\[23;0t.*Stopped.*PROMPT> /m)
        assert_cooked(writer)
        nil while receive(1) # more than it waits to be stopped
        assert_not_match(/seen=|\e\[\?2004h\e/, @seen)
        writer.write("fg\n")
        expect(painted)
        writer.write("x")
        expect(/x/)
        writer.write("\x1A")
        expect(/Stopped.*PROMPT> /m)
        writer.write("fg\n")
        expect(painted)
        writer.write("q")
        expect(/PROMPT> /)
        assert_cooked(writer)
      end
    end
  end

  test "suspend lends a cooked terminal to another program and paints again" do
    session("sh", "-c", ruby(STOPPABLE)) do |writer|
      expect(/seen=\./)
      writer.write("v")
      mode = expect(/\e\[\?1049l(.*)given\./m)[1]
      assert_match(/(?<![-\w])icanon\b/, mode)
      assert_match(/(?<![-\w])echo\b/, mode)
      expect(/\e\[\?1049h.*\e\[2J.*seen=\./m)
      writer.write("x")
      expect(/x/)
      writer.write("q")
      assert_restored(status: 0)
    end
  end

  # A shell may have started the tests with INT ignored, which the app would inherit.
  # The program it runs rescues the signal, as `puts` in a trap can find the one it
  # interrupts still writing, and deadlock.
  INTERRUPTIBLE = <<~'RUBY'
    trap("INT", "DEFAULT")
    Kudamono.run do
      state seen: ""
      on("q") { quit }
      on("v") do
        program = "begin; puts 'ready.'; $stdout.flush; sleep 5; rescue Interrupt; puts 'caught.'; end"
        suspend { system(RbConfig.ruby, "-e", program) }
      end
      on { |key| state.seen += key.to_s }
      view { label "seen=#{state.seen}." }
    end
  RUBY

  test "ctrl+c in a program run by suspend is for that program, not the app" do
    # Without a shell of its own around it, which Ctrl+C would reach as well.
    session(RbConfig.ruby, "-w", "-Ilib", "-rkudamono", "-e", INTERRUPTIBLE) do |writer|
      expect(/seen=\./)
      writer.write("v")
      expect(/ready\./)
      writer.write("\x03")
      expect(/caught\..*seen=\./m)
      writer.write("x")
      expect(/x/)
      writer.write("q")
      assert_restored(status: 0)
    end
  end

  test "ctrl+z goes on by itself where there is no job control to stop for" do
    session("sh", "-c", ruby(STOPPABLE)) do |writer|
      expect(/seen=\./)
      writer.write("\x1A")
      expect(/\e\[\?1049l.*\e\[\?1049h.*\e\[2J.*seen=\./m)
      writer.write("q")
      assert_restored(status: 0)
    end
  end

  test "the picker example picks a line of a pipe for the shell" do
    picker = [RbConfig.ruby, "-w", "examples/picker.rb"].shelljoin
    command = "choice=$(printf 'apple\\nbanana\\n' | #{picker}); echo \"got=[$choice]\""
    session("sh", "-c", command) do |writer|
      expect(/2\/2/)
      writer.write("ba")
      expect(/1\/2/)
      writer.write("\r")
      expect(/got=\[banana\]/)
      assert_restored(status: 0)
    end
  end

  test "the picker example gives back the bytes of a line that is not valid text" do
    picker = [RbConfig.ruby, "-w", "examples/picker.rb"].shelljoin
    # A name in Latin-1, shown here as the numbers of its bytes, as it is no text to match.
    command = "printf 'caf\\351\\n' | #{picker} | od -An -tx1"
    session("sh", "-c", command) do |writer|
      expect(/1\/1/)
      writer.write("\r")
      expect(/63 +61 +66 +e9 +0a/)
      assert_restored(status: 0)
    end
  end

  test "the picker example fails when nothing is picked" do
    command = "printf '' | #{[RbConfig.ruby, "-w", "examples/picker.rb"].shelljoin}"
    session("sh", "-c", command) do |writer|
      expect(/0\/0/)
      writer.write("\e")
      assert_restored(status: 1)
    end
  end

  test "the steps example says which step failed, and exits with status 1" do
    # Every step of the example sleeps, so this makes its first one fail.
    app = 'def sleep(*) = raise("boom"); $0 = File.expand_path("examples/steps.rb"); load $0'
    session(RbConfig.ruby, "-w", "-e", app) do |writer|
      expect(/✗ .*Fetch sources .*boom/)
      assert_restored(status: 1)
      assert_not_include @everything, "terminated with exception"
    end
  end

  test "the steps example stopped before it has finished exits with status 1" do
    session(RbConfig.ruby, "-w", "examples/steps.rb") do |writer|
      expect(/Fetch sources/)
      writer.write("q")
      expect(/stopped/)
      assert_restored(status: 1)
    end
  end

  test "the files example runs with a mouse and turns it off again" do
    session(RbConfig.ruby, "-w", "examples/files.rb", "examples") do |writer|
      expect(/\e\[\?1000h\e\[\?1006h/)
      expect(/counter\.rb/)
      writer.write("q")
      expect(/\e\[\?1006l\e\[\?1000l/)
      assert_restored(status: 0)
    end
  end
end
