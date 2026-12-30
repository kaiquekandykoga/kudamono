# frozen_string_literal: true

require_relative "style"

module Kudamono
  # An app's named colours, as they are on one background.
  class Theme
    # What `theme` can declare colours for; nil is for both backgrounds.
    BACKGROUNDS = [nil, :light, :dark].freeze
    # The styles that name a colour.
    COLOURED = %i[fg bg underline_colour].freeze
    private_constant :COLOURED

    # The colours of one `theme` word, checked and copied.
    def self.declaration(background, colours)
      unless BACKGROUNDS.include?(background)
        raise ArgumentError, "theme takes :light or :dark, not #{background.inspect}"
      end

      colours.to_h do |name, colour|
        colour = Style.own(colour)
        Style.check!(colour)
        [name.to_sym, colour]
      end
    end

    # `declared` holds the colours for each of BACKGROUNDS that has any.
    def initialize(declared, background)
      # A name without a colour here is false: nil would leave a span's style unnamed,
      # and it is to have the terminal's own colour.
      names = declared.values.flat_map(&:keys).to_h { |name| [name, nil] }
      colours = names.merge(declared.fetch(nil, {}), declared.fetch(background, {}))
      @colours = colours.transform_values { |colour| colour || false }.freeze
    end

    # `options` with the names in fg:, bg: and underline_colour: replaced by their colours.
    def resolve(options)
      return options unless options.key?(:fg) || options.key?(:bg) || options.key?(:underline_colour)

      options.to_h { |key, value| [key, COLOURED.include?(key) ? @colours.fetch(value, value) : value] }
    end

    # The same for the style hashes in the spans of a label.
    def spans(content)
      return content unless content.is_a?(Array)

      content.map do |span|
        next span unless span.is_a?(Array) && span.size == 2 && span.last.is_a?(Hash)

        [span.first, resolve(span.last)]
      end
    end
  end
end
