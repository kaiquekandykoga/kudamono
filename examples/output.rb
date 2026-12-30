# frozen_string_literal: true

require_relative "../lib/kudamono"
require "open3"

Output = Kudamono.app do
  # Nothing but what a terminal shows nothing of, the last of which may still be on its way.
  # What erases or moves is left out.
  SILENT = /\A(?:
    \e\[(?:[0-9;:]*m|\?[0-9;]*[hl]|[0-9]*\ q) # colours, private modes and the cursor's shape
    | \e\][^\a\e]*(?:\a|\e\\)                 # titles, progress and other OSC
    | \e[()*+][0-~]                           # character sets
    | \e[=>78]                                # keypad modes, the cursor saved and restored
    | [\x00-\x07\x0E\x0F]                     # controls, among them the bell
  )*+
  (?:\e(?:\[(?:\?[0-9;]*|[0-9;:]*|[0-9]*\ )?|\][^\a\e]*\e?|[()*+])?)?\z/x

  # To the first column, or further left than any line is long: as good as "\r".
  TO_LINE_START = /\e\[(?:[01]?G|\d{3,}D)/n

  title "Output"
  state lines: [], note: "running", pasted: nil

  on("q", :esc) { quit }
  on(:ctrl_l) { redraw }
  on(:paste) do |text|
    count = text.each_grapheme_cluster.count
    state.pasted = "pasted #{count} character#{"s" unless count == 1}"
  end

  view do
    # Left and right scroll to the end of the long lines.
    horizontal name: :across, scroll: true, title: "Output", grow: 1 do
      # Only the lines in sight are built, however many there are.
      newest = state.lines.size - 1
      vertical count: state.lines.size, scroll_to: newest do |index|
        label expand_tabs(state.lines[index]), wrap: false
      end
    end
    label [state.note, state.pasted, "q to quit"].compact.join(" · "), dim: true, wrap: false
  end

  # As in a terminal, a tab goes to the next multiple of 8 columns. The line may hold
  # colours, which take none.
  def expand_tabs(line)
    *cells, last = line.scrub.split("\t", -1)
    cells.map { |cell| cell + " " * (8 - (Kudamono::Width.of(Kudamono::Width.clean(cell)) % 8)) }.join + last.to_s
  end

  # A finished line. Its colours carry on to the next ones until they are reset.
  def add(line)
    show line
    @look = look_after(line)
  end

  # Only the last lines can be seen, so an endless command must not pile them up.
  def show(line)
    before, shown, = around_shown(line.b)
    state.lines << (look_after(before) + shown).force_encoding(Encoding::UTF_8)
    state.lines.shift if state.lines.size > 1_000
  end

  # The one sequence that selects what is in force once `bytes` are written after the
  # finished lines, or "" if that is the plain look.
  def look_after(bytes)
    look = @look.to_s
    return look unless bytes.include?("\e")

    # On a line of its own, the "x" can't end a sequence that is cut short.
    overrides = Kudamono::Ansi.parse("#{look}#{bytes}\nx").last.last
    overrides.empty? ? "" : Kudamono::Style.new(**overrides).to_s(:full, true)
  end

  # What the command wrote, in whatever pieces it came. A line without a newline yet is the
  # last one, and is replaced as more of it arrives.
  def receive(bytes)
    state.lines.pop if @open
    # The unfinished line is kept as it came, so this also finds a move cut between reads.
    text = (@rest.to_s.b + bytes.b).gsub(TO_LINE_START, "\r")
    *whole, @rest = text.split("\n", -1)
    whole.each { |line| add line }
    @rest = bounded(still_shown(@rest.to_s))
    partial = without_cut_character(@rest)
    @open = !partial.empty?
    show partial if @open
  end

  # At the end an unfinished line is as finished as it gets, cut characters and all.
  def finish
    receive("\n") unless @rest.to_s.empty?
  end

  # Without what a carriage return has printed over, but for its colours. That return
  # stays, and what follows it, while nothing shows there: more may be read that does.
  def still_shown(bytes)
    before, found, tail = bytes.rpartition("\r")
    return bytes if found.empty? || !tail.match?(SILENT)

    head, shown, after = around_shown(before)
    kept = stand_in("", head) + shown
    # Behind a return of its own, so that the next time it is folded in again.
    colours = stand_in(kept, after)
    kept << "\r#{colours}" unless colours.empty?
    "#{kept}\r#{tail}"
  end

  # What takes the place of `dropped` after `kept`: nothing, if it leaves the look as it was.
  def stand_in(kept, dropped)
    was = look_after(kept)
    now = look_after(kept + dropped)
    return "" if now == was

    now.empty? ? "\e[0m" : now
  end

  # A line that doesn't end is broken off, so that it can't grow without limit.
  def bounded(bytes)
    while bytes.bytesize > 65_536
      head = without_cut_sequence(without_cut_character(bytes.byteslice(0, 65_536)))
      add head
      bytes = bytes.byteslice(head.bytesize..)
    end
    bytes
  end

  # Without the start of an escape sequence at the end, unless that is all there is:
  # something has to be broken off.
  def without_cut_sequence(bytes)
    cut = bytes.sub(/\e(?:\][^\a\e]*\e?|\[[0-?]*[ -\/]*|[ -\/]*)\z/n, "")
    cut.empty? ? bytes : cut
  end

  # Without the start of a character whose other bytes are still to come.
  def without_cut_character(bytes)
    bytes.sub(/(?:[\xC2-\xDF]|[\xE0-\xEF][\x80-\xBF]?|[\xF0-\xF4][\x80-\xBF]{0,2})\z/n, "")
  end

  # What comes before what a terminal shows of a line, that, and what comes after: it
  # shows what follows the last carriage return that has text after it.
  def around_shown(bytes)
    parts = bytes.split("\r")
    at = parts.rindex { |part| !part.match?(SILENT) }
    return [bytes, "", ""] unless at

    [parts[0...at].join, parts[at], parts[(at + 1)..].join]
  end

  # Runs the command in its own process group, so `stop` reaches its children too.
  def follow(*command)
    input, output, @process = Open3.popen2e(*command, pgroup: true)
    input.close
    @reader = Thread.new do
      read(output) { |bytes| post { receive bytes } }
      post { finish }
      status = @process.value
      post { state.note = status.exited? ? "exited with #{status.exitstatus}" : "killed by signal #{status.termsig}" }
    end
  rescue SystemCallError => error
    state.note = error.message
  end

  # Gives the block what there is to read as soon as it is there, until the end.
  def read(output)
    loop { yield output.readpartial(16_384) }
  rescue EOFError
    # Everything that holds the output open has ended.
  end

  # The reader lives while the command runs or anything holds its output open,
  # which covers children that outlive the command.
  def stop
    Process.kill(:TERM, -@process.pid) if @reader&.alive?
  rescue Errno::ESRCH, Errno::EPERM
    # The group ended in the meantime; macOS says EPERM if it has only just ended.
  end
end

if $PROGRAM_NAME == __FILE__
  app = Output.new
  command = ARGV.empty? ? ["sh", "-c", "while true; do date; sleep 1; done"] : ARGV
  app.follow(*command)
  begin
    app.run
  ensure
    app.stop
  end
end
