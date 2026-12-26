# frozen_string_literal: true

require_relative "../lib/kudamono"

Dashboard = Kudamono.app do
  title "Dashboard"
  state ticks: 0

  every(1) { state.ticks += 1 }
  on("q", :esc) { quit }

  # A made-up load between 0 and 1.
  def usage(offset) = (Math.sin((state.ticks + offset) / 3.0) + 1) / 2

  def gauge(name, value)
    vertical title: name do
      horizontal gap: 1 do
        bar value, value > 0.8 ? :red : :green
        label "#{(value * 100).round}%", width: 4, align: :right, wrap: false
      end
    end
  end

  # Two coloured labels sharing a line by weight make a progress bar.
  def bar(value, colour)
    horizontal grow: 1 do
      label "", bg: colour, grow: value
      label "", bg: :bright_black, grow: 1 - value
    end
  end

  def table(header, rows)
    grid columns: [:auto] * header.size, column_gap: 2 do
      header.each { |name| label name, bold: true, wrap: false }
      rows.flatten.each { |cell| label cell, wrap: false }
    end
  end

  view do
    grid columns: 2, gap: 1 do
      gauge "CPU", usage(0)
      gauge "Memory", usage(4)
    end
    vertical title: "Services", grow: 1 do
      table %w[name port status], [["web", 80, "up"], ["database", 5432, "up"], ["cache", 6379, "idle"]]
    end
    horizontal gap: 1 do
      label "Up #{state.ticks}s", wrap: false, grow: 1
      label "q: quit", wrap: false, dim: true
    end
  end
end

Dashboard.run if $PROGRAM_NAME == __FILE__
