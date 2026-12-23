# frozen_string_literal: true

# A table that is edited in place: `ruby examples/table.rb`.
require_relative "../lib/kudamono"

# What is typed stays as text, so that "7." can be on its way to "7.5".
Supply = Struct.new(:name, :amount, :price) do
  def cost = (Float(amount, exception: false) || 0) * (Float(price, exception: false) || 0)
end

Table = Kudamono.app do
  title "Table"
  state items: [Supply.new("Coffee", "2", "15.00"), Supply.new("Tea", "3", "3.50"), Supply.new("Sugar", "4", "0.25")],
        sorted: nil

  on(:ctrl_n, help: "add") { add }
  on(:ctrl_o, help: "sort") { sort }
  on(:esc, help: "quit") { quit }

  def columns = [:grow, 8, 8]

  # The name of an input, which follows its record wherever it is sorted to.
  def cell(item, field) = "#{field} #{item.object_id}"

  def add
    state.items << Supply.new("", "1", "0.00")
    focus cell(state.items.last, :name)
  end

  def remove(item)
    index = state.items.index { |other| other.equal?(item) }
    state.items.delete_at(index)
    neighbour = state.items[index] || state.items.last
    focus cell(neighbour, :name) if neighbour
  end

  def sort
    fields = Supply.members
    state.sorted = fields[state.sorted ? (fields.index(state.sorted) + 1) % fields.size : 0]
    state.items.sort_by! do |item|
      value = item[state.sorted]
      state.sorted == :name ? value.downcase : Float(value, exception: false) || 0
    end
  end

  # A grid of its own for each row, so that Ctrl+D knows which record has the focus.
  def row(item)
    grid columns: columns, column_gap: 2, keys: { ctrl_d: -> { remove(item) } }, help: { ctrl_d: "delete" } do
      Supply.members.each { |field| input field, in: item, name: cell(item, field) }
    end
  end

  def total = format("%.2f", state.items.sum(&:cost))

  def footer = help.map { |keys, text| "#{keys.first.to_s.sub("_", "+")}: #{text}" }.join("  ")

  view do
    # To type at once: the rows can have the focus too, and come first.
    focus(cell(state.items.first, :name)) if focused?(nil) && !state.items.empty?

    vertical title: "Supplies", border: :round, grow: 1 do
      grid columns: columns, column_gap: 2 do
        Supply.members.each { |field| label field.capitalize, bold: true }
      end
      vertical name: :rows, scroll: true, grow: 1 do
        state.items.each { |item| row(item) }
      end
    end
    count = "#{state.items.size} item#{"s" unless state.items.size == 1} · total #{total}"
    label state.sorted ? "#{count} · sorted by #{state.sorted}" : count
    label "tab: next  ctrl+_: undo  ctrl+y: redo", dim: true, wrap: :ellipsis
    label footer, dim: true, wrap: :ellipsis
  end
end

Table.run(mouse: true) if $PROGRAM_NAME == __FILE__
