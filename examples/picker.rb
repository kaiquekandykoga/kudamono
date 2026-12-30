# frozen_string_literal: true

# A fuzzy picker for pipes: `choice=$(ls | ruby examples/picker.rb)`.
require_relative "../lib/kudamono"

# Fuzzy matching: the characters of each word of the query, in order but not
# necessarily together.
module Fuzzy
  # What a matched character counts, and what it counts on top of that for following
  # the one before, for starting a word and for being in the case typed.
  HIT = 16
  RUN = 8
  START = 10
  CASED = 4
  # The most that starting late, and gaps, take away.
  FAR = 15
  BOUNDARIES = " -_./"

  # What a query asks for. Case only matters if it has a capital. Made once for all
  # the lines looked through.
  Query = Data.define(:words, :cased) do
    def self.read(text) = new(text.split(/[[:space:]]+/).reject(&:empty?), text.match?(/\p{Upper}/))
  end

  # nil, or the score and the places of the characters matched.
  def match(query, text) = seek(Query.read(query), text)

  def seek(query, text)
    hay = query.cased ? text : fold(text)
    score = 0
    places = nil
    query.words.each do |word|
      points, found = best(word, text, hay)
      return unless found

      score += points
      places = places ? places | found : found
    end
    return [0, []] unless places

    # Of two that match alike, the shorter is better.
    [(score * 1000) - [text.length, 999].min, query.words.size > 1 ? places.sort : places]
  end

  private

  # Small letters, one for one, so that the places stay.
  def fold(text)
    small = text.downcase
    return small if small.length == text.length

    text.each_char.map { |char| char.downcase.length == 1 ? char.downcase : char }.join
  end

  # The score and places of the best of the ways tried, or nil. The word as it is, at
  # the start of a word, can't be beaten by much, and one character has no other way.
  def best(word, text, hay)
    found = whole(word, text, hay)
    return found && [score(word, text, found), found] if word.length == 1 || (found && word_start?(text, found.first))

    scattered = tightest(word, hay) or return
    ways = [found, scattered, initials(word, text, hay)].compact.uniq
    ways.map { |places| [score(word, text, places), places] }.max_by(&:first)
  end

  # The word as it is: where it starts a word, or else where it first is.
  def whole(word, text, hay)
    first = at = hay.index(word) or return
    at = hay.index(word, at + 1) until !at || word_start?(text, at)
    start = at || first
    (start...(start + word.length)).to_a
  end

  # The first place where all of it has been seen, and back from there the nearest
  # places of its characters.
  def tightest(word, hay)
    at = -1
    word.each_char { |char| at = hay.index(char, at + 1) or return }
    at += 1
    word.reverse.each_char.map { |char| at = hay.rindex(char, at - 1) }.reverse
  end

  # Each character at the start of a word, as far as the rest still has room, which
  # `latest`, the last places it could be, tells. Only for a word that `tightest` has
  # found. nil if none of them starts a word this way.
  def initials(word, text, hay)
    latest = latest_places(word, hay)
    places = []
    at = -1
    started = false
    while places.size < word.length
      char = word[places.size]
      start = hay.index(char, at + 1)
      at = start
      start = hay.index(char, start + 1) until !start || start > latest[places.size] || word_start?(text, start)
      if start && start <= latest[places.size]
        at = start
        started = true
      end
      places << at
    end
    places if started
  end

  def latest_places(word, hay)
    places = Array.new(word.length)
    at = hay.length
    index = word.length
    places[index] = at = hay.rindex(word[index], at - 1) while (index -= 1) >= 0
    places
  end

  def score(word, text, places)
    points = 0
    before = nil
    index = 0
    places.each do |at|
      points += HIT
      points += RUN if before == at - 1
      points += START if word_start?(text, at)
      points += CASED if text[at] == word[index]
      before = at
      index += 1
    end
    first = places.first
    gaps = before - first + 1 - index
    points - (first < FAR ? first : FAR) - (gaps < FAR ? gaps : FAR)
  end

  def word_start?(text, at)
    return true if at.zero?

    before = text[at - 1]
    BOUNDARIES.include?(before) || (text[at].match?(/\p{Upper}/) && before.match?(/\p{Lower}/))
  end
end

Picker = Kudamono.app do
  extend Fuzzy

  title "Pick"
  theme accent: :cyan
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

  # The lines that match, the best first, and those that match alike in the order given.
  def search
    query = plain(state.query)
    state.found = query.match?(/[^[:space:]]/) ? ranked(query) : state.items
    state.selected = 0
  end

  def ranked(text)
    query = Fuzzy::Query.read(text)
    found = state.items.each_with_index.filter_map do |item, index|
      score, = self.class.seek(query, plain(item))
      [-score, index, item] if score
    end
    found.sort!.map(&:last)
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

  # What the label of a row shows, with what the query matched picked out. A character
  # with a colour of its own keeps it.
  def highlighted(line)
    return line unless state.query.match?(/[^[:space:]]/)

    cells = Kudamono::Ansi.parse(line).flat_map { |text, look| text.grapheme_clusters.map { |char| [char, look] } }
    matched = matched_cells(cells.map(&:first))
    spans = cells.each_with_index.map do |(char, look), index|
      [char, matched[index] ? look.merge(bold: true, fg: look[:fg] || :accent) : look]
    end
    spans.chunk_while { |one, other| one.last == other.last }.map { |run| [run.map(&:first).join, run.first.last] }
  end

  # Which of the characters shown the query matches, looked for as `search` does.
  def matched_cells(chars)
    searched = chars.map { |char| plain(char) }
    owners = searched.each_with_index.flat_map { |text, index| [index] * text.length }
    _, places = self.class.match(plain(state.query), searched.join)
    places.to_a.to_h { |place| [owners[place], true] }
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
        line = highlighted(expand_tabs(one_row(state.found[index])))
        label line, wrap: false, reverse: index == state.selected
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
