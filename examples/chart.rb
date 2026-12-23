# frozen_string_literal: true

# Charts drawn with `draw`, fed by a timer: `ruby examples/chart.rb`. Space pauses.
require_relative "../lib/kudamono"

Chart = Kudamono.app do
  title "Chart"
  theme accent: :cyan, muted: :bright_black
  state tick: 100, running: true

  every(0.2, if: :running) { state.tick += 1 }
  on(" ", help: "pause or go on") { state.running = !state.running }
  on("q", :esc, help: "quit") { quit }

  # A made-up load between 0 and 1, the same on every run.
  def load_at(tick) = (0.5 + (0.3 * Math.sin(tick / 4.0)) + (0.2 * Math.sin(tick / 11.0))).clamp(0, 1)

  # The newest `count` loads, the latest last.
  def recent(count) = (state.tick - count + 1..state.tick).map { |tick| load_at(tick) }

  # An eighth of a cell for each level, so that a bar is eight times as exact as the rows.
  def block(level) = " ▁▂▃▄▅▆▇█"[level]

  def bars(area)
    recent(area.width).each_with_index do |load, x|
      eighths = (load * area.height * 8).round
      area.height.times do |up|
        area.write(x, area.height - 1 - up, block((eighths - (up * 8)).clamp(0, 8)))
      end
    end
  end

  def sparkline(area)
    recent(area.width).each_with_index { |load, x| area.write(x, 0, block(1 + (load * 7).round)) }
  end

  def footer
    help.map { |keys, text| "#{keys.first == " " ? "space" : keys.first}: #{text}" }.join("  ")
  end

  view do
    vertical title: state.running ? "Load" : "Load (paused)", border: :round, fg: :muted, grow: 1 do
      draw(grow: 1, fg: :accent, &:bars)
    end
    horizontal gap: 1 do
      label "now #{(load_at(state.tick) * 100).round}%", width: 8
      draw(height: 1, grow: 1, fg: :accent, &:sparkline)
    end
    label footer, wrap: :ellipsis, dim: true
  end
end

Chart.run if $PROGRAM_NAME == __FILE__
