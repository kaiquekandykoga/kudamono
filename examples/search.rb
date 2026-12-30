# frozen_string_literal: true

require_relative "../lib/kudamono"

Search = Kudamono.app do
  title "Search"
  fruits = %w[Apple Apricot Banana Blueberry Cherry Grape Lemon Mango Orange Peach Pear Plum].freeze
  state query: "", found: fruits, selected: 0, picked: nil

  on(change: :query) do |query|
    # `strip` would leave Unicode spaces, such as the ideographic one.
    wanted = query[/[^[:space:]](?:.*[^[:space:]])?/m].to_s
    state.found = fruits.grep(/#{Regexp.escape(wanted)}/i)
    state.selected = 0
  end
  on(:esc) { quit }

  def choose(index)
    state.selected = index.clamp(0, [state.found.size - 1, 0].max)
  end

  view do
    # The name makes the list keep its place, but typing stays in the input.
    focus(:query) if focused?(:found)

    overlay grow: 1 do
      moves = { up: -> { choose state.selected - 1 }, down: -> { choose state.selected + 1 } }
      vertical title: "Search", border: :round, fg: :cyan, grow: 1, keys: moves do
        input(:query, placeholder: "Type a fruit") { state.picked = state.found[state.selected] }
        vertical name: :found, grow: 1, scroll_to: state.selected, scrollbar: true do
          state.found.each_with_index do |fruit, index|
            label fruit, wrap: false, reverse: index == state.selected
          end
        end
      end
      if state.picked
        vertical title: "Picked", padding: 1, gap: 1, keys: { esc: -> { state.picked = nil } } do
          label "You picked #{state.picked}."
          button("OK") { state.picked = nil }
        end
      end
    end
    label "up/down: select  enter: pick  esc: close or quit", wrap: false, dim: true
  end
end

Search.run if $PROGRAM_NAME == __FILE__
