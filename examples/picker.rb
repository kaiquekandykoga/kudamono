# frozen_string_literal: true

# A fuzzy picker for pipes: `choice=$(ls | ruby examples/picker.rb)`.
require_relative "../lib/kudamono"

Picker = Kudamono.app do
  title "Pick"
  fruits = %w[apple apricot banana blueberry cherry grape lemon mango orange peach pear plum].freeze
  state items: fruits, found: fruits, query: "", selected: 0, picked: nil

  # The lines of a pipe or a file, which need not be valid text. They keep their bytes, as a
  # file name that is picked has to name its file.
  def self.lines(input) = input.binmode.read.force_encoding(Encoding::UTF_8).lines(chomp: true)

  on(change: :query) { search }
  on(:esc) { quit }

  def offer(items)
    state.items = items
    search
  end

  # The characters of the query in order. Each skips what is not it, so a line is read only once.
  def search
    wanted = plain(state.query).scan(/[^[:space:]]/).map { |char| Regexp.escape(char) }
    pattern = Regexp.new("\\A#{wanted.map { |char| "[^#{char}]*#{char}" }.join}", Regexp::IGNORECASE)
    state.found = state.items.select { |item| pattern.match?(plain(item)) }
    state.selected = 0
  end

  # What is seen of a line, as its label shows it, and one spelling for each accented letter.
  # Most lines are plain ASCII and are taken as they are, and only what holds a sequence
  # or an overstrike is cleaned, so that a long list stays fast.
  def plain(text)
    text = text.scrub unless text.valid_encoding?
    return text if text.ascii_only? && !text.match?(/[\e\b]/)

    text = Kudamono::Width.clean(text).tr("\n", " ") if text.match?(/[\e\b\u0080-\u009F]/)
    text.ascii_only? ? text : text.unicode_normalize(:nfc)
  end

  def move(step)
    state.selected = (state.selected + step).clamp(0, [state.found.size - 1, 0].max)
  end

  # A line may hold a form feed or an escape sequence that moves down, which would give
  # it a second row. Only for the latter are the colours given up.
  def one_row(text)
    text = text.scrub.gsub(/\R/, " ")
    seen = Kudamono::Width.clean(text, tabs: true)
    seen.include?("\n") ? seen.tr("\n", " ") : text
  end

  # As in a terminal, a tab goes to the next multiple of 8 columns. The line may hold
  # colours, which take none.
  def expand_tabs(line)
    *cells, last = line.split("\t", -1)
    cells.map { |cell| cell + " " * (8 - (Kudamono::Width.of(Kudamono::Width.clean(cell)) % 8)) }.join + last.to_s
  end

  def pick
    state.picked = state.found[state.selected]
    quit if state.picked
  end

  view do
    # The name makes the list keep its place, but typing stays in the input.
    focus(:query) if focused?(:found)

    vertical keys: { %i[up ctrl_p] => -> { move(-1) }, %i[down ctrl_n] => -> { move(1) } } do
      input(:query, placeholder: "Type to filter") { pick }
      # Leaving a row for the query and one for the count.
      shown = [state.found.size, 10, [screen.height - 2, 1].max].min
      vertical name: :found, count: state.found.size, scroll_to: state.selected, height: shown do |index|
        label expand_tabs(one_row(state.found[index])), wrap: false, reverse: index == state.selected
      end
      label "#{state.found.size}/#{state.items.size}", dim: true
    end
  end
end

if $PROGRAM_NAME == __FILE__
  app = Picker.new
  app.offer(Picker.lines($stdin)) unless $stdin.tty?
  app.run(inline: true)
  app.state.picked ? puts(app.state.picked) : exit(1)
end
