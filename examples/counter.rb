# frozen_string_literal: true

require_relative "../lib/kudamono"

Counter = Kudamono.app do
  title "Counter"
  state count: 0

  on("+", :up) { state.count += 1 }
  on("-", :down) { state.count -= 1 }
  on("q", :esc) { quit }

  view do
    vertical title: "Counter", border: :round, fg: :cyan do
      label state.count, align: :center, bold: true
    end
    horizontal gap: 1 do
      button("-") { state.count -= 1 }
      button("+") { state.count += 1 }
      label "q to quit", wrap: false, dim: true
    end
  end
end

Counter.run if $PROGRAM_NAME == __FILE__
