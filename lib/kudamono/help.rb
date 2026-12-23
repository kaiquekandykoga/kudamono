# frozen_string_literal: true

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

    # What can be used with the focus at the end of `path`, the widgets from the root
    # down to it: what its layouts describe, the innermost first, then the app's own
    # table, without the keys that something further in takes.
    def self.usable(path, app_table)
      leaf = path.last unless path.last.is_a?(Widgets::Layout)
      inner = []
      found = path.reverse_each.flat_map do |widget|
        table = widget.descriptions.reject do |key, _|
          takers = inner.select { |taker| taker.takes?(key) }
          # A layout may describe what the focused widget inside does with a key.
          !takers.empty? && (takers != [leaf] || widget.takes?(key))
        end
        inner << widget
        entries(table)
      end
      (found + entries(app_table.reject { |key, _| inner.any? { |taker| taker.takes?(key) } })).freeze
    end

    # Pairs of the keys and the text they share.
    def self.entries(table)
      table.group_by { |_, description| description }.map do |description, pairs|
        [pairs.map(&:first).freeze, description.text].freeze
      end
    end
    private_class_method :entries
  end
end
