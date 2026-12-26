# frozen_string_literal: true

require_relative "../lib/kudamono"
require "open3"

Output = Kudamono.app do
  # Nothing but colours and private modes, such as the one that shows the cursor, the last of
  # which may still be on its way.
  SILENT = /\A(?:\e\[[0-9;:]*m|\e\[\?[0-9;]*[hl])*(?:\e(?:\[\??[0-9;:]*)?)?\z/

  title "Output"
  state lines: [], note: "running"

  on("q", :esc) { quit }
  on(:ctrl_l) { redraw }
  on(:paste) do |text|
    count = text.each_grapheme_cluster.count
    state.note = "pasted #{count} character#{"s" unless count == 1}"
  end

  view do
    # Only the lines in sight are built, however many there are.
    newest = state.lines.size - 1
    vertical title: "Output", grow: 1, count: state.lines.size, scroll_to: newest do |index|
      label expand_tabs(state.lines[index]), wrap: false
    end
    label "#{state.note} · q to quit", dim: true, wrap: false
  end

  # As in a terminal, a tab goes to the next multiple of 8 columns. The line may hold
  # colours, which take none.
  def expand_tabs(line)
    *cells, last = line.scrub.split("\t", -1)
    cells.map { |cell| cell + " " * (8 - (Kudamono::Width.of(Kudamono::Width.clean(cell)) % 8)) }.join + last.to_s
  end

  # Only the last lines can be seen, so an endless command must not pile them up.
  def add(line)
    state.lines << as_shown(line)
    state.lines.shift if state.lines.size > 1_000
  end

  # What the command wrote, in whatever pieces it came. A line without a newline yet is the
  # last one, and is replaced as more of it arrives.
  def receive(bytes)
    state.lines.pop if @open
    *whole, @rest = (@rest.to_s + bytes).split("\n", -1)
    whole.each { |line| add line }
    @rest = bounded(still_shown(@rest.to_s))
    partial = without_cut_character(@rest)
    @open = !partial.empty?
    add partial if @open
  end

  # At the end an unfinished line is as finished as it gets, cut characters and all.
  def finish
    receive("\n") unless @rest.to_s.empty?
  end

  # Without what a carriage return has printed over. That return stays, and what follows it,
  # while nothing shows there: more may be read that does.
  def still_shown(bytes)
    before, found, tail = bytes.rpartition("\r")
    return bytes if found.empty? || !tail.match?(SILENT)

    "#{after_return(before)}\r#{tail}"
  end

  # A line that doesn't end is broken off, so that it can't grow without limit.
  def bounded(bytes)
    while bytes.bytesize > 65_536
      head = without_cut_character(bytes.byteslice(0, 65_536))
      add head
      bytes = bytes.byteslice(head.bytesize..)
    end
    bytes
  end

  # Without the start of a character whose other bytes are still to come.
  def without_cut_character(bytes)
    bytes.sub(/(?:[\xC2-\xDF]|[\xE0-\xEF][\x80-\xBF]?|[\xF0-\xF4][\x80-\xBF]{0,2})\z/n, "")
  end

  # As a terminal shows it: what follows the last carriage return that has text after it.
  def as_shown(line) = after_return(line.b).force_encoding(Encoding::UTF_8)

  def after_return(bytes) = bytes.split("\r").reverse_each.find { |part| !part.match?(SILENT) }.to_s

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
