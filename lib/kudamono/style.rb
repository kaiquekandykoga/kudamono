# frozen_string_literal: true

module Kudamono
  # Immutable text appearance. `to_s` is the escape sequence that selects it.
  Style = Data.define(:fg, :bg, :bold, :dim, :italic, :underline, :reverse) do
    def initialize(fg: nil, bg: nil, bold: false, dim: false, italic: false, underline: false, reverse: false)
      fg = Style.own(fg || nil)
      bg = Style.own(bg || nil)
      [fg, bg].each { |colour| Style.check!(colour) }
      super(fg:, bg:, bold:, dim:, italic:, underline:, reverse:)
    end

    # A colour string as frozen UTF-8: the caller may change its own in place, which
    # the diff would then not see. One that can't be converted is left to `check!`.
    def self.own(colour)
      return colour unless colour.is_a?(String)

      colour = colour.encode(Encoding::UTF_8) unless colour.encoding == Encoding::UTF_8
      colour.frozen? ? colour : colour.dup.freeze
    rescue EncodingError
      colour
    end

    def self.check!(colour)
      valid = case colour
              when nil then true
              when Symbol then Style::COLOURS.include?(colour)
              when Integer then colour.between?(0, 255)
              when String then hex?(colour)
              end
      raise ArgumentError, "unknown colour #{colour.inspect}" unless valid
    end

    # Anything else would make match? raise.
    def self.hex?(colour)
      colour.encoding == Encoding::UTF_8 && colour.valid_encoding? && colour.match?(/\A#\h{6}\z/)
    end

    def merge(other)
      other = Style.new(**other) if other.is_a?(Hash)
      with(**other.to_h.select { |_, value| value })
    end

    def to_s
      codes = [0]
      Style::ATTRIBUTES.each { |name, code| codes << code if public_send(name) }
      codes.concat(colour_codes(fg, 30)) if fg
      codes.concat(colour_codes(bg, 40)) if bg
      "\e[#{codes.join(";")}m"
    end

    private

    def colour_codes(colour, base)
      case colour
      when Symbol
        index = Style::COLOURS.index(colour)
        [index < 8 ? base + index : base + 60 + index - 8]
      when Integer then [base + 8, 5, colour]
      else [base + 8, 2, *colour.delete("#").scan(/../).map(&:hex)]
      end
    end
  end

  names = %i[black red green yellow blue magenta cyan white]
  Style::COLOURS = (names + names.map { |name| :"bright_#{name}" }).freeze
  Style::ATTRIBUTES = { bold: 1, dim: 2, italic: 3, underline: 4, reverse: 7 }.freeze
end
