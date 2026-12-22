# frozen_string_literal: true

require_relative "../lib/kudamono"

Dashboard = Kudamono.app do
  title "Dashboard"
  state ticks: 0

  every(1) { state.ticks += 1 }
  on("q", :esc) { quit }

  # A made-up load between 0 and 1.
  def usage(offset) = (Math.sin((state.ticks + offset) / 3.0) + 1) / 2

  def gauge(label, value)
    box title: label, grow: 1 do
      row gap: 1 do
        progress value, grow: 1, fg: value > 0.8 ? :red : :green
        text "#{(value * 100).round}%", width: 4, align: :right
      end
    end
  end

  view do
    row gap: 1 do
      gauge "CPU", usage(0)
      gauge "Memory", usage(4)
    end
    box title: "Services", grow: 1 do
      table [["web", 80, "up"], ["database", 5432, "up"], ["cache", 6379, "idle"]],
            header: %w[name port status]
    end
    row do
      text "Up #{state.ticks}s"
      spacer
      text "q: quit", dim: true
    end
  end
end

Dashboard.run if $PROGRAM_NAME == __FILE__
