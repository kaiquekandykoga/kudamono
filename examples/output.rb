# frozen_string_literal: true

require_relative "../lib/kudamono"
require "open3"

Output = Kudamono.app do
  title "Output"
  state lines: [], note: "running"

  on("q", :esc) { quit }
  on(:ctrl_l) { redraw }
  on(:paste) do |text|
    count = text.each_grapheme_cluster.count
    state.note = "pasted #{count} character#{"s" unless count == 1}"
  end

  view do
    shown = state.lines.last([screen.height - 3, 0].max)
    # A line holding line breaks takes several rows, so scroll to keep the newest in sight.
    vertical title: "Output", grow: 1, scroll_to: shown.size - 1 do
      shown.each { |line| label line, wrap: false }
    end
    label "#{state.note} · q to quit", dim: true, wrap: false
  end

  # Only the last lines can be seen, so an endless command must not pile them up.
  def add(line)
    state.lines << line
    state.lines.shift if state.lines.size > 1_000
  end

  # Runs the command in its own process group, so `stop` reaches its children too.
  def follow(*command)
    input, output, @process = Open3.popen2e(*command, pgroup: true)
    input.close
    @reader = Thread.new do
      output.each_line(chomp: true) { |line| post { add line } }
      status = @process.value
      post { state.note = status.exited? ? "exited with #{status.exitstatus}" : "killed by signal #{status.termsig}" }
    end
  rescue SystemCallError => error
    state.note = error.message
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
