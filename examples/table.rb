# frozen_string_literal: true

# A table that is edited in place: `ruby examples/table.rb`.
require_relative "../lib/kudamono"

# What is typed stays as text, so that "7." can be on its way to "7.5".
Supply = Struct.new(:name, :amount, :price) do
  # What is typed as a number; 0 if it is none, or is too big to be one.
  def self.number(text)
    # `Float` reads hexadecimal and Ruby's underscores, which are no numbers for a table.
    return 0 if text.match?(/\A\s*[+-]?0x|_/i)

    # Commas are read only where each one sets off three digits of the whole part.
    text = text.delete(",") if text.match?(/\A\s*[+-]?\d{1,3}(?:,\d{3})+(?:\.\d*)?\s*\z/)
    # Ruby before 3.4 refuses a point with no digit after it.
    value = quiet_float(text.sub(/(?<=\d)\.(?=\s*\z)/, ""))
    value&.finite? ? value : 0
  end

  # Ruby warns of "1e999" on the screen that the app is drawing on.
  def self.quiet_float(text)
    verbose, $VERBOSE = $VERBOSE, nil
    Float(text, exception: false)
  ensure
    $VERBOSE = verbose
  end

  # Exact, as a float makes a little less than 0.525 of 1.5 times 0.35. From the number
  # rather than the text, as the digits of "1e999999999" would take for ever.
  def self.exact(text) = Rational(number(text).to_s)

  # What is beyond what a float holds counts as 0.
  def self.bounded(value) = value.abs <= Float::MAX.to_r ? value : 0

  def cost = Supply.bounded(Supply.exact(amount) * Supply.exact(price))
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
    column = Supply.members.find { |field| focused?(cell(item, field)) } || :name
    index = state.items.index { |other| other.equal?(item) }
    state.items.delete_at(index)
    neighbour = state.items[index] || state.items.last
    focus cell(neighbour, column) if neighbour
  end

  def sort
    fields = Supply.members
    # On to the next field only from records that are in order: else the same one again.
    state.sorted = sorted? ? fields[(fields.index(state.sorted) + 1) % fields.size] : state.sorted || fields.first
    # The place breaks ties, as sorting alone would shuffle equal records.
    state.items.sort_by!.with_index { |item, index| [sort_value(item), index] }
  end

  def sort_value(item)
    value = item[state.sorted]
    state.sorted == :name ? unaccented(value) : Supply.number(value)
  end

  # So that an accented letter sorts with its plain one, not after z.
  def unaccented(name) = name.scrub.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").downcase

  # Records added or edited since the last sort may be out of its order.
  def sorted?
    state.sorted && state.items.each_cons(2).all? { |a, b| (sort_value(a) <=> sort_value(b)) <= 0 }
  end

  # A grid of its own for each row, so that Ctrl+D knows which record has the focus.
  def row(item)
    grid columns: columns, column_gap: 2, keys: { ctrl_d: -> { remove(item) } }, help: { ctrl_d: "delete" } do
      Supply.members.each { |field| input field, in: item, name: cell(item, field) }
    end
  end

  # A cost that would take the sum beyond what a float holds counts as 0.
  def sum
    state.items.reduce(0) do |sum, item|
      with_item = sum + item.cost
      Supply.bounded(with_item) == with_item ? with_item : sum
    end
  end

  # Rounds half away from zero.
  def total = format("%.2f", sum.round(2))

  def footer = help.map { |keys, text| "#{keys.first.to_s.sub("_", "+")}: #{text}" }.join("  ")

  view do
    # To type at once: the rows can have the focus too, and come first.
    focus(cell(state.items.first, :name)) if focused?(nil) && !state.items.empty?

    vertical title: "Supplies", border: :round, grow: 1 do
      grid columns: columns, column_gap: 2 do
        Supply.members.each { |field| label field.capitalize, bold: true, wrap: false }
      end
      vertical name: :rows, scroll: true, grow: 1 do
        state.items.each { |item| row(item) }
      end
    end
    count = "#{state.items.size} item#{"s" unless state.items.size == 1} · total #{total}"
    label sorted? ? "#{count} · sorted by #{state.sorted}" : count, wrap: :ellipsis
    label "tab: next  ctrl+_: undo  ctrl+y: redo", dim: true, wrap: :ellipsis
    label footer, dim: true, wrap: :ellipsis
  end
end

Table.run(mouse: true) if $PROGRAM_NAME == __FILE__
