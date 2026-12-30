# frozen_string_literal: true

require_relative "../lib/kudamono"

Todo = Kudamono.app do
  title "Todo"
  # `done` says of each item, by its place, whether it is finished.
  state items: ["Buy fruit"], done: [], draft: "", selected: 0

  on(:up) { choose state.selected - 1 }
  on(:down) { choose state.selected + 1 }
  on(:ctrl_d) do
    state.items.delete_at(state.selected)
    state.done.delete_at(state.selected)
    choose state.selected
  end
  on(:ctrl_t) { state.done[state.selected] = !state.done[state.selected] unless state.items.empty? }
  on(:esc) { quit }

  def choose(index)
    state.selected = index.clamp(0, [state.items.size - 1, 0].max)
  end

  view do
    # The name makes the list keep its place, but typing stays in the input.
    focus(:draft) if focused?(:items)

    vertical title: "Todo", border: :round, fg: :cyan, grow: 1 do
      input(:draft, placeholder: "New item") do |value|
        # Without the spaces around it, Unicode ones too; nil if that is all there is.
        item = value[/[^[:space:]](?:.*[^[:space:]])?/m]
        if item
          state.items << item
          # So that the list scrolls to it.
          choose state.items.size - 1
        end
        state.draft = ""
      end
      vertical name: :items, grow: 1, scroll_to: state.selected do
        state.items.each_with_index do |item, index|
          label item, wrap: false, reverse: index == state.selected, strike: state.done[index] == true
        end
      end
    end
    horizontal gap: 2 do
      label "#{state.items.size} item#{"s" unless state.items.size == 1}", wrap: false, bold: true
      label "", grow: 1
      label "up/down: select  ^t: done  ^d: delete  esc: quit", wrap: false, dim: true
    end
  end
end

Todo.run if $PROGRAM_NAME == __FILE__
