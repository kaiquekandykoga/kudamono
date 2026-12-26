# frozen_string_literal: true

# An installer's progress below the prompt: `ruby examples/steps.rb`.
require_relative "../lib/kudamono"

Steps = Kudamono.app do
  title "Steps"
  state current: "", done: 0, total: 0, frame: 0, working: false, failed: false

  every(0.1, if: :working) { state.frame += 1 }
  on("q", :esc, :ctrl_c) do
    say "stopped", fg: :yellow
    quit
  end

  # Made-up steps and the seconds each takes.
  def plan = [["Fetch sources", 0.6], ["Resolve packages", 1.1], ["Compile", 1.8], ["Run checks", 0.9]]

  # Works through the steps on a thread of its own, which is returned. Only what is
  # posted touches the state. The block does a step that takes that many seconds.
  def work(steps = plan, &run)
    run ||= ->(seconds) { sleep seconds }
    state.total = steps.size
    state.working = !steps.empty?
    @worker = Thread.new do
      steps.each do |name, seconds|
        post { state.current = name }
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        begin
          run.call(seconds)
        rescue StandardError, ScriptError, SystemStackError => error
          # Else the thread would die with a report over the region, and the app spin on.
          break post { abandon(name, error) }
        end
        took = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        post { finish(name, took) }
      end
      # Else it is `finish` that quits, after the last step.
      post { quit } if steps.empty?
    end
  end

  def finish(name, took)
    say [["✓ ", { fg: :green }], "#{name} ", [format("%.1fs", took), { dim: true }]]
    state.done += 1
    return if state.done < state.total

    state.working = false
    quit
  end

  def abandon(name, error)
    # Cleaned first: a pattern raises on broken text, and a line of sequences looks blank.
    reason = Kudamono::Width.clean(error.message).lines.find { |line| line.match?(/[^[:space:]]/) }&.chomp
    reason ||= error.class.to_s
    say [["✗ ", { fg: :red }], "#{name} ", [reason, { dim: true }]]
    state.failed = true
    state.working = false
    quit
  end

  def finished? = state.done == state.total

  # A step only sleeps, so it can be cut off anywhere.
  def stop
    @worker&.kill
    @worker&.join
  end

  def progress(area)
    filled = state.total.zero? ? 0 : area.width * state.done / state.total
    area.write(0, 0, "█" * filled, fg: :green)
    area.write(filled, 0, "░" * (area.width - filled), dim: true)
  end

  view do
    horizontal gap: 1 do
      label "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"[state.frame % 10], fg: :cyan, width: 1
      label state.current, wrap: :ellipsis, grow: 1
    end
    horizontal gap: 1 do
      draw(height: 1, grow: 1, &:progress)
      label "#{state.done}/#{state.total}"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  app = Steps.new
  app.work
  begin
    app.run(inline: true)
  ensure
    app.stop
  end
  # Also when stopped, so that what comes after in a script doesn't run.
  exit 1 unless app.finished?
end
