# frozen_string_literal: true

require_relative "../lib/kudamono"

Counter = Kudamono.app do
  title "Counter"
  state count: 0

  on("+", :up) { state.count += 1 }
  on("-", :down) { state.count -= 1 }
  on("q", :esc) { quit }

  view do
    box title: "Counter", border: :round, fg: :cyan do
      text state.count, align: :center, bold: true
    end
    text "+/- to change, q to quit", dim: true
  end
end

Counter.run if $PROGRAM_NAME == __FILE__
