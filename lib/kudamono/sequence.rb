# frozen_string_literal: true

module Kudamono
  # Keys pressed one after another, such as "g g": the parts as `on` writes keys,
  # joined by spaces, with the space bar written "space".
  module Sequence
    TEXT = /\A[^ ]+(?: [^ ]+)+\z/

    # The parts of a text that names two keys or more; nil for any other.
    def self.parts(text) = (text.split if TEXT.match?(text))

    def self.written(key) = key == " " ? "space" : key.to_s

    # The keys of a written sequence, as the parser gives them.
    def self.keys(sequence) = sequence.split.map { |part| key(part) }

    def self.first(sequence) = key(sequence[/\A[^ ]+/])

    def self.match?(key) = key.is_a?(String) && TEXT.match?(key)

    # Whether a sequence in `table`, from names to actions, goes on after `key`.
    def self.begins?(table, key)
      return false unless key.is_a?(String) || key.is_a?(Symbol)

      prefix = "#{written(key)} "
      table.any? { |name, action| action && follows?(name, prefix) }
    end

    def self.follows?(name, prefix) = name.is_a?(String) && name.start_with?(prefix)

    def self.key(part)
      return " " if part == "space"

      part.grapheme_clusters.size == 1 ? part : part.to_sym
    end
    private_class_method :key
  end
end
