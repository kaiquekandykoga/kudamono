# frozen_string_literal: true

require_relative "sequence"

module Kudamono
  # Descriptions of key bindings. A table of them maps each key to its
  # description, in the order declared; keys described together share one.
  module Help
    # One `help:` text. Told apart by identity, so that equal texts stay apart.
    class Description
      attr_reader :text

      def initialize(text) = @text = text.to_s.dup.freeze
    end

    # The latest description of a key is the one it has; nil or false leaves it none.
    def self.describe(table, keys, text)
      description = Description.new(text) if text
      keys.each do |key|
        table.delete(key)
        table[key] = description if description
      end
    end

    # The app's bindings, described or not, asked about keys as a layout is.
    Bindings = Data.define(:table) do
      def bound?(key) = !!table[key]
      alias_method :takes?, :bound?
      def begins?(key) = Sequence.begins?(table, key)
    end
    private_constant :Bindings

    # What can be used with the focus at the end of `path`, the widgets from the root
    # down to it: what its layouts describe, the innermost first, then the app's own
    # table, without what pressing the keys would not run. While a sequence is
    # `pending`, only the sequences that can still follow. `bindings` are the app's.
    def self.usable(path, app_table, bindings, pending = nil)
      widgets = pending ? path.grep(Widgets::Layout) : path
      # In the order that a key is offered to them.
      levels = [*widgets.reverse, Bindings.new(bindings)]
      tables = [*widgets.reverse.map(&:descriptions), app_table]
      leaf = path.last unless path.last.is_a?(Widgets::Layout)
      follows = followers(pending) if pending
      # The starts up to what is pending have been passed by.
      from = pending ? pending.split.size + 1 : 1

      levels.zip(tables).each_with_index.flat_map do |(level, table), depth|
        inner = levels.take(depth)
        entries(table.reject do |key, _|
          (follows && !follows.(key)) || taken_within?(inner, leaf, level, key) || cut_off?(levels, key, from)
        end)
      end.freeze
    end

    # Tells the sequences that go on after `pending`, each only the first time.
    def self.followers(pending)
      prefix = "#{pending} "
      seen = {}
      ->(key) { Sequence.follows?(key, prefix) && !seen.key?(key) && (seen[key] = true) }
    end

    # Whether something in `inner`, further in than `widget`, keeps `key` from it.
    def self.taken_within?(inner, leaf, widget, key)
      return inner.any? { |taker| taker.bound?(key) || taker.begins?(key) } if Sequence.match?(key)

      takers = inner.select { |taker| taker.takes?(key) || taker.begins?(key) }
      # A layout may describe what the focused widget inside does with a key.
      !takers.empty? && (takers != [leaf] || widget.takes?(key))
    end

    # Whether a sequence never gets to its end, as a start of it, of `from` keys or
    # more, runs what is bound to it.
    def self.cut_off?(levels, key, from)
      return false unless Sequence.match?(key)

      parts = key.split
      (from...parts.size).any? do |size|
        runs?(levels, size == 1 ? Sequence.first(key) : parts.take(size).join(" "), first: size == 1)
      end
    end

    # As keys are dispatched: the innermost level that has a use for `key` runs it if
    # bound there, and else waits for a longer sequence. Only the `first` key of a
    # sequence is also what widgets take on their own, such as to scroll.
    def self.runs?(levels, key, first:)
      level = levels.find { |at| (first ? at.takes?(key) : at.bound?(key)) || at.begins?(key) }
      !!level && (level.bound?(key) || !level.begins?(key))
    end

    # Pairs of the keys and the text they share.
    def self.entries(table)
      table.group_by { |_, description| description }.map do |description, pairs|
        [pairs.map(&:first).freeze, description.text].freeze
      end
    end
    private_class_method :entries, :followers, :taken_within?, :cut_off?, :runs?
  end
end
