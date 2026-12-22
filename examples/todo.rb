# frozen_string_literal: true

require_relative "../lib/kudamono"

Todo = Kudamono.app do
  title "Todo"
  state items: ["Buy fruit"], draft: "", selected: 0

  on(:ctrl_d) { state.items.delete_at(state.selected) }
  on(:esc) { quit }

  def summary = "#{state.items.size} items"

  view do
    box title: "Todo", border: :round, fg: :cyan, grow: 1 do
      input(:draft, placeholder: "New item") do |value|
        state.items << value unless value.strip.empty?
        state.draft = ""
      end
      list :selected, state.items, grow: 1
    end
    row gap: 2 do
      text summary, bold: true
      spacer
      text "tab: switch  ^d: delete  esc: quit", dim: true
    end
  end
end

Todo.run if $PROGRAM_NAME == __FILE__
