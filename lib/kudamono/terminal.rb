# frozen_string_literal: true

require "io/console"
require_relative "error"
require_relative "width"

module Kudamono
  # The only object that touches the TTY.
  class Terminal
    # Presses, the wheel and motion while a button is held, reported in the SGR form.
    MOUSE_ON = "\e[?1000h\e[?1006h\e[?1002h"
    MOUSE_OFF = "\e[?1002l\e[?1006l\e[?1000l"
    # All motion too, for `mouse: :hover`.
    HOVER_ON = "\e[?1003h"
    HOVER_OFF = "\e[?1003l"

    # What `mouse:` true or :hover turns on, and off again.
    def self.mouse_on(mouse) = ("#{MOUSE_ON}#{HOVER_ON if mouse == :hover}" if mouse)

    def self.mouse_off(mouse) = ("#{HOVER_OFF if mouse == :hover}#{MOUSE_OFF}" if mouse)
    # The kitty keyboard protocol, to tell keys apart (flag 1) and to get the key of the
    # base layout too (flag 4), so that Ctrl works in any. Each screen has a stack of
    # flags: entering pushes, and writing the mode again must only set them.
    KEYBOARD_PUSH = "\e[>5u"
    KEYBOARD_SET = "\e[=5u"
    KEYBOARD_POP = "\e[<u"
    # Has the terminal say when its window gets or loses the focus.
    FOCUS_ON = "\e[?1004h"
    FOCUS_OFF = "\e[?1004l"
    # And report when its colour scheme turns light or dark.
    SCHEME_ON = "\e[?2031h"
    SCHEME_OFF = "\e[?2031l"
    # xterm's modifyOtherKeys, which tmux answers to: Shift+Enter and the like get
    # sequences of their own. Writing it twice does no harm.
    OTHER_KEYS_ON = "\e[>4;1m"
    OTHER_KEYS_OFF = "\e[>4;0m"

    # What `keyboard:` true or :tmux turns on, and off again.
    def self.keyboard_on(keyboard, push)
      return OTHER_KEYS_ON if keyboard == :tmux

      (push ? KEYBOARD_PUSH : KEYBOARD_SET) if keyboard
    end

    def self.keyboard_off(keyboard)
      return OTHER_KEYS_OFF if keyboard == :tmux

      KEYBOARD_POP if keyboard
    end

    # Asks for the background colour (OSC 11), and what an answer looks like.
    BACKGROUND_QUERY = "\e]11;?\e\\"
    BACKGROUND_ANSWER = /(?:\e\]|\xC2?\x9D)11;[^\x00-\x1F\x7F]*(?:\a|\e\\|\xC2?\x9C)/n
    # OSC 9;4, which shows the progress of some work, such as on the tab.
    PROGRESS_OFF = "\e]9;4;0\a"
    PROGRESS_UNKNOWN = "\e]9;4;3\a"
    # Older terminals show any OSC 9 as a message, so only those known to take it.
    PROGRESSING_TERMS = /\A(?:xterm-)?ghostty\z/
    ITERM_WITH_PROGRESS = [3, 6, 6].freeze
    private_constant :PROGRESS_OFF, :PROGRESS_UNKNOWN, :PROGRESSING_TERMS, :ITERM_WITH_PROGRESS
    # What names a terminal known to show OSC 9 as a notification.
    NOTIFYING_TERMS = /\A(?:xterm-)?(?:kitty|ghostty|foot|wezterm)(?:-|\z)/
    NOTIFYING_PROGRAMS = %w[iTerm.app ghostty WezTerm WarpTerminal].freeze
    private_constant :NOTIFYING_TERMS, :NOTIFYING_PROGRAMS
    # For this long after asking an answer is taken to be on its way, and on leaving
    # this long is waited for it.
    ANSWER_DUE = 1
    ANSWER_WAIT = 0.1
    private_constant :BACKGROUND_QUERY, :BACKGROUND_ANSWER, :ANSWER_DUE, :ANSWER_WAIT

    # What a run turns on: the alternate screen unless it is inline, a hidden cursor,
    # bracketed paste and, if asked for, the mouse, the keyboard protocol and reports of
    # the window's focus and colour scheme. `push:` is for entering the mode, once;
    # `unmode` undoes that.
    def self.mode(inline: false, mouse: false, keyboard: false, focus: false, scheme: false, push: false)
      "#{"\e[?1049h" unless inline}\e[?25l\e[?2004h#{mouse_on(mouse)}#{keyboard_on(keyboard, push)}" \
        "#{FOCUS_ON if focus}#{SCHEME_ON if scheme}"
    end

    # And what undoes it, with any paint that was cut off. Without an alternate
    # screen, such as on the Linux console, the shell goes on from the cursor, so
    # it is left on a clear bottom row. An inline app's region is erased instead, and
    # its paint may have left autowrap off.
    def self.unmode(inline: false, mouse: false, keyboard: false, focus: false, scheme: false, progress: false)
      reports = "#{PROGRESS_OFF if progress}#{SCHEME_OFF if scheme}#{FOCUS_OFF if focus}"
      off = "#{reports}#{keyboard_off(keyboard)}#{mouse_off(mouse)}\e[?2004l\e[?25h"
      return "\e[?2026l\e[0m\e[?7h\r\e[J#{off}" if inline

      "\e[?2026l\e[0m#{off}\e[999;1H\e[K\e[?1049l"
    end

    # The mode of a full-screen run.
    MODE = mode.freeze
    # What names a terminal that shows 24 bit colours.
    TRUE_COLOUR_TERMS = /direct|truecolor|kitty|ghostty|alacritty|wezterm|\A(?:xterm-)?(?:foot|rio)(?:-|\z)/
    # What names a terminal known to have the keyboard protocol. Others may print the
    # request, or take it for "restore cursor".
    KEYBOARD_TERMS = /\A(?:xterm-)?(?:kitty|ghostty|foot|alacritty|wezterm|rio)(?:-|\z)/
    KEYBOARD_PROGRAMS = %w[ghostty wezterm iterm.app warpterminal rio].freeze
    # What names a terminal known to have styles and colours of underlines.
    UNDERLINE_TERMS = /\A(?:xterm-)?(?:kitty|ghostty|foot|alacritty|wezterm)(?:-|\z)/
    UNDERLINE_PROGRAMS = %w[kitty ghostty wezterm foot alacritty iterm.app vscode].freeze
    # How long `stop_job` waits to be stopped and to go on again.
    NAP = 0.01
    STOP_NAPS = 50
    # What Ctrl+C and Ctrl+\ send in cooked mode, and what `Signal.trap` calls
    # the handlers that Ruby starts with.
    KEY_SIGNALS = %w[INT QUIT].freeze
    RUBY_HANDLERS = %w[DEFAULT SYSTEM_DEFAULT].freeze
    FALLBACK_SIZE = [80, 24].freeze
    # What a terminal that is gone raises: EIO on Linux, ENXIO on FreeBSD, and macOS
    # the others too.
    GONE = [Errno::EIO, Errno::ENOTTY, Errno::ENXIO, Errno::EBADF].freeze

    # Without `input:` or `output:`, `open` takes $stdin or $stdout, or the
    # controlling terminal in place of the one that is not a TTY.
    def initialize(input: nil, output: nil, env: ENV)
      @given_input = @input = input
      @given_output = @output = output
      @env = env
      @modes = {}
      @away = false
      @asked_at = nil
      # What shows the progress now, if anything does.
      @progress = nil
    end

    # The colours to paint with: :full, 256, or :none if the user asked for none.
    def colours
      return :none unless @env["NO_COLOR"].to_s.empty?
      return :full if %w[truecolor 24bit].include?(@env["COLORTERM"].to_s.downcase)
      return :full if @env["WT_SESSION"] || TRUE_COLOUR_TERMS.match?(@env["TERM"].to_s)

      256
    end

    # :light or :dark, going by COLORFGBG, such as "15;0" or "0;default;15", whose
    # last number is the background's colour.
    def background
      colour = Integer(@env["COLORFGBG"].to_s.split(";").last.to_s, 10, exception: false)
      colour == 7 || (9..15).cover?(colour) ? :light : :dark
    end

    # The answer comes with the input. The Linux console and dumb terminals have none.
    def ask_background
      # While lent out, the answer would go to the other program.
      return if @suspended || %w[linux dumb].include?(@env["TERM"])

      write(BACKGROUND_QUERY)
      @asked_at = now
    end

    def background_answered
      @asked_at = nil
    end

    # Whether to ask for the keyboard protocol. A multiplexer is itself the terminal,
    # though the variables of the one around it are still set inside.
    def keyboard?
      return false if multiplexed?

      term = @env["TERM"].to_s

      KEYBOARD_TERMS.match?(term) || set?("KITTY_WINDOW_ID") || set?("ALACRITTY_WINDOW_ID") ||
        KEYBOARD_PROGRAMS.include?(@env["TERM_PROGRAM"].to_s.downcase)
    end

    # Whether underlines can be curly, dotted and so on, and have a colour of their own.
    def underlines?
      return false if multiplexed?

      UNDERLINE_TERMS.match?(@env["TERM"].to_s) || set?("VTE_VERSION") || set?("WT_SESSION") ||
        set?("KITTY_WINDOW_ID") || set?("ALACRITTY_WINDOW_ID") ||
        UNDERLINE_PROGRAMS.include?(@env["TERM_PROGRAM"].to_s.downcase)
    end

    # What a run turned on, to be written again.
    def mode = Terminal.mode(**@modes)

    # `modes` are those of `Terminal.mode`, without the keyboard's, which is decided here.
    def open(**modes)
      @modes = keyboard_mode ? modes.merge(keyboard: keyboard_mode) : modes
      @progress = nil
      @input = @given_input || terminal_for($stdin)
      @output = @given_output || terminal_for($stdout)
      unless @input&.tty? && @output&.tty?
        raise Error, "Kudamono needs an interactive terminal; stdin and stdout must be a TTY"
      end

      remembering_cooked_mode do
        in_raw_mode do
          @wakes, @waker = IO.pipe
          write(enter)
          yield
        ensure
          restore
          close_pipe
        end
      end
    end

    # Gives the terminal back while the block runs, as it was before `open`.
    def suspend
      return yield if @suspended

      ignoring_key_signals do
        give_back
        yield
      ensure
        take_again
      end
    end

    # Stops the whole job, as Ctrl+Z does to a program in normal mode, and returns
    # when it goes on.
    def stop_job
      # In the group of the session leader no shell can continue the job, and some
      # systems, such as FreeBSD, would stop it for good.
      return if Process.getsid == Process.getpgrp

      stop_until_continued
    end

    # Back to the mode `open` set, after another run has left it.
    def resume
      return if @suspended

      @away = false
      write("#{mode}#{@progress}")
    end

    # Back to the main screen until `resume`, for an inline app run from a full-screen one.
    def leave_screen
      return if @suspended

      @away = true
      write("\e[?1049l")
    end

    # Until `resume`, for a run inside this one that has no use for the mouse.
    def mouse_off
      write(Terminal.mouse_off(@modes[:mouse]).to_s) unless @suspended
    end

    # Raw mode again, which a program run by the app may have left.
    def reclaim
      @input.raw!
    rescue *GONE
      nil
    end

    def size
      rows, columns = output.winsize
      [columns, rows].zip(FALLBACK_SIZE).map { |length, fallback| length.positive? ? length : fallback }
    rescue *GONE
      FALLBACK_SIZE # The terminal is gone, which the next `read` reports.
    end

    # Bytes that arrived, :wake if only `wake` was called, nil after `timeout`
    # seconds without either, or :eof.
    def read(timeout)
      ready, = IO.select([@input, @wakes].compact, nil, nil, timeout)
      return unless ready

      woken = drain if ready.include?(@wakes)
      (read_input if ready.include?(@input)) || (:wake if woken)
    rescue EOFError, *GONE
      :eof
    end

    # Ends a `read` that is waiting. Safe from any thread and from signal handlers.
    def wake
      @waker&.write_nonblock(".", exception: false)
      nil
    rescue IOError, Errno::EPIPE
      # Closed since it was read, so there is no wait left to end.
    end

    # A terminal that is gone is not an error here: the next `read` reports the end.
    def write(data)
      target = unconverted
      target.write(data)
      target.flush
    rescue *GONE
      nil
    end

    def title=(title)
      write("\e]0;#{Width.clean(title).tr("\n", " ")}\a")
    end

    # `text` is clean and on one line. OSC 9 where it is known to show, or else the bell.
    def notify(text)
      return write("\a") if text.empty? || !notifications?

      # A number at the start would be taken for a command.
      write("\e]9;#{" " if text.match?(/\A\d/)}#{text}\a")
    end

    # nil, true or a number from 0 to 1. Kept, to be shown again after `suspend`.
    def progress=(value)
      return unless progress?

      shown = progress_code(value)
      return if shown == @progress

      write(shown || PROGRESS_OFF)
      @progress = shown
    end

    private

    def progress_code(value)
      return unless value

      value == true ? PROGRESS_UNKNOWN : "\e]9;4;1;#{(value * 100).round}\a"
    end

    def progress?
      return false if multiplexed?
      return true if set?("WT_SESSION") || @env["ConEmuANSI"] == "ON" || PROGRESSING_TERMS.match?(@env["TERM"].to_s)

      case @env["TERM_PROGRAM"]
      when "ghostty" then true
      when "iTerm.app" then (program_version <=> ITERM_WITH_PROGRESS) >= 0
      else false
      end
    end

    def program_version = @env["TERM_PROGRAM_VERSION"].to_s.split(".").map(&:to_i)

    def notifications?
      return false if multiplexed?

      NOTIFYING_PROGRAMS.include?(@env["TERM_PROGRAM"]) || NOTIFYING_TERMS.match?(@env["TERM"].to_s) ||
        set?("KITTY_WINDOW_ID")
    end

    def keyboard_mode
      return true if keyboard?

      :tmux if tmux?
    end

    def multiplexed? = set?("TMUX") || set?("STY") || @env["TERM"].to_s.start_with?("tmux", "screen")

    # Not inside screen, which would hand the request on.
    def tmux? = !set?("STY") && (set?("TMUX") || @env["TERM"].to_s.start_with?("tmux"))

    def stop_until_continued
      continued = false
      previous = Signal.trap(:CONT) do |number|
        continued = true
        previous.call(number) if previous.respond_to?(:call)
      end
      Process.kill(:TSTP, 0)
      # The stop can come a moment after `kill` returns. Counting naps rather than
      # time leaves out how long the job is stopped, and TSTP may be ignored.
      STOP_NAPS.times { continued ? break : sleep(NAP) }
    ensure
      Signal.trap(:CONT, previous || "SYSTEM_DEFAULT")
    end

    # Before the first `open`, what was given or else $stdout.
    def output = @output || $stdout

    # A pipe or a file is left alone: the interface goes to the terminal itself.
    # nil without a controlling terminal.
    def terminal_for(standard)
      !standard.closed? && standard.tty? ? standard : IO.console
    end

    # The mode to give the terminal back in. A run inside another one finds it raw,
    # so it takes the outer one's.
    def remembering_cooked_mode
      outer = Thread.current.thread_variable_get(:kudamono_cooked_mode)
      @cooked = outer || (@input.console_mode if @input.respond_to?(:console_mode))
      Thread.current.thread_variable_set(:kudamono_cooked_mode, @cooked)
      yield
    ensure
      Thread.current.thread_variable_set(:kudamono_cooked_mode, outer)
    end

    def give_back
      @suspended = true
      write(leave)
      discard_answer
      @input.console_mode = @cooked
    rescue *GONE
      nil
    end

    def take_again
      @away = false
      reclaim
      write(enter)
      @suspended = false
    end

    # As system(3) does: the keys are for the program run, though the app is in the
    # same process group. A block that does nothing rather than "IGNORE", which the
    # program would inherit. A handler of the app's own stays.
    def ignoring_key_signals
      replaced = {}
      (KEY_SIGNALS & Signal.list.keys).each do |name|
        previous = Signal.trap(name) { nil }
        next replaced[name] = previous if RUBY_HANDLERS.include?(previous)

        Signal.trap(name, previous)
      end
      yield
    ensure
      replaced.each { |name, previous| Signal.trap(name, previous) }
    end

    def set?(name) = !@env[name].to_s.empty?

    # Saves the title and enters the mode; and the reverse.
    def enter = "\e[22;0t#{Terminal.mode(**@modes, push: true)}#{@progress}"

    def leave
      # A run that ends after `leave_screen` pushed on the screen it left.
      back = "\e[?1049h" if @away && @modes[:keyboard] == true
      "#{back}#{Terminal.unmode(**@modes, progress: !@progress.nil?)}\e[23;0t"
    end

    # Terminals get the text's own UTF-8 bytes. An output with an encoding would
    # convert them, so its descriptor is written to without one.
    def unconverted
      return output unless output.respond_to?(:external_encoding) && output.external_encoding && output.fileno

      output.flush
      IO.new(output.fileno, "wb", autoclose: false)
    end

    # Raw mode cannot be left on a terminal that is gone. Only that failure is
    # ignored: errors of the block, and from entering raw mode, still raise.
    def in_raw_mode
      finished = false
      failure = result = nil
      @input.raw do
        result = yield
        finished = true
      rescue Exception => e # even a signal: it is only kept, to be raised again
        failure = e
        raise
      end
      result
    rescue *GONE
      # The block's error, such as a SIGHUP, matters more than the one from leaving.
      raise failure, cause: failure.cause if failure
      raise unless finished

      result
    end

    def close_pipe
      [@waker, @wakes].each { |io| io&.close }
      @waker = @wakes = nil
    end

    # Empties the pipe, which holds no more than this.
    def drain
      @wakes.read_nonblock(65_536, exception: false)
      true
    end

    # Only called when there is input, so it does not wait. read_nonblock would leave
    # O_NONBLOCK set on the open file that the shell and later programs go on to read.
    def read_input = @input.readpartial(4096)

    # An answer that came after leaving would be typed into the shell, so what comes
    # is read and dropped while still in raw mode, keys and all.
    def discard_answer
      asked_at, @asked_at = @asked_at, nil
      return unless asked_at && now - asked_at < ANSWER_DUE

      deadline = now + ANSWER_WAIT
      heard = +"".b
      until heard.match?(BACKGROUND_ANSWER)
        left = deadline - now
        break unless left.positive? && IO.select([@input], nil, nil, left)

        heard << @input.readpartial(4096).b
      end
    rescue EOFError, IOError, SystemCallError
      # Gone, so there is no shell to type into.
    end

    def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    def restore
      write(leave)
      discard_answer
    rescue IOError, SystemCallError
      # The terminal is gone, so there is nothing left to restore.
    end
  end
end
