# frozen_string_literal: true

require_relative "width"

module Kudamono
  # Immutable text appearance. `to_s` is the escape sequence that selects it.
  Style = Data.define(:fg, :bg, :bold, :dim, :italic, :underline, :underline_colour, :strike, :reverse, :link) do
    def initialize(fg: nil, bg: nil, bold: false, dim: false, italic: false, underline: false, underline_colour: nil,
                   strike: false, reverse: false, link: nil)
      fg = Style.own(fg || nil)
      bg = Style.own(bg || nil)
      underline_colour = Style.own(underline_colour || nil)
      [fg, bg, underline_colour].each { |colour| Style.check!(colour) }
      underline = Style.underlining(underline)
      strike ||= false
      link = link ? Style.url(link) : nil
      super(fg:, bg:, bold:, dim:, italic:, underline:, underline_colour:, strike:, reverse:, link:)
    end

    # true, the name of a kind, or false.
    def self.underlining(underline)
      return underline || false if [true, false, nil].include?(underline) || Style::UNDERLINES.key?(underline)

      raise ArgumentError, "unknown underline #{underline.inspect}"
    end

    # What a hash of styles given by an app changes: checked, copied and cleaned, with
    # only the members it names. A nil one is not named, and false turns off.
    def self.overrides(styles)
      styles = styles.compact
      new(**styles).to_h.slice(*styles.keys)
    end

    # A link as it can be sent to a terminal: ASCII without spaces or control
    # characters, or nil if nothing is left of it.
    def self.url(link)
      text = Width.utf8(link.to_s).gsub(/[\u0000-\u001F\u007F-\u009F]/, "")
      text = text.gsub(/[^!-~]/) { |char| char.bytes.map { |byte| format("%%%02X", byte) }.join }
      text.freeze unless text.empty?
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

    # `colours` is what the terminal can show: :full, 256 or :none. `underlines` says
    # that it has styles and colours of underlines.
    def to_s(colours = :full, underlines = false)
      codes = [0]
      Style::ATTRIBUTES.each do |name, code|
        value = public_send(name) or next
        codes << (name == :underline && underlines && value != true ? Style::UNDERLINES[value] : code)
      end
      codes.concat(colour_codes(fg, 30, colours)) if fg && colours != :none
      codes.concat(colour_codes(bg, 40, colours)) if bg && colours != :none
      codes << underline_colour_code(colours) if underlines && underline && underline_colour && colours != :none
      "\e[#{codes.join(";")}m"
    end

    private

    # In the form with colons, which a terminal that doesn't know it skips as one.
    def underline_colour_code(colours)
      # A named colour has no code of its own here, only its number.
      name = underline_colour.is_a?(Symbol)
      colour = colour_codes(name ? Style::COLOURS.index(underline_colour) : underline_colour, 50, colours)
      colour[1] == 2 ? "58:2::#{colour.drop(2).join(":")}" : colour.join(":")
    end

    def colour_codes(colour, base, colours)
      colour = Palette.nearest(colour) if colours == 256 && colour.is_a?(String)
      case colour
      when Symbol
        index = Style::COLOURS.index(colour)
        [index < 8 ? base + index : base + 60 + index - 8]
      when Integer then [base + 8, 5, colour]
      else [base + 8, 2, *colour.delete("#").scan(/../).map(&:hex)]
      end
    end
  end

  # The nearest of the 256 colours to a "#rrggbb" one. The first 16 are left out, as
  # terminals let their users change them.
  module Palette
    LEVELS = [0, 95, 135, 175, 215, 255].freeze
    GREYS = (0..23).map { |i| 8 + (10 * i) }.freeze
    MAX_CACHED = 4096
    CACHE = {}
    private_constant :LEVELS, :GREYS, :MAX_CACHED, :CACHE

    def self.nearest(hex)
      CACHE[hex] || begin
        CACHE.clear if CACHE.size >= MAX_CACHED
        CACHE[hex] = find(hex.delete("#").scan(/../).map(&:hex))
      end
    end

    # Each channel is nearest on its own in the cube, and the nearest grey is the one
    # nearest the mean.
    def self.find(rgb)
      cube = rgb.map { |value| nearest_index(LEVELS, value) }
      grey = nearest_index(GREYS, rgb.sum / 3.0)
      red, green, blue = cube
      return 232 + grey if distance(rgb, [GREYS[grey]] * 3) < distance(rgb, LEVELS.values_at(*cube))

      16 + (36 * red) + (6 * green) + blue
    end

    def self.nearest_index(values, value) = values.each_index.min_by { |i| (values[i] - value).abs }

    def self.distance(one, other) = one.zip(other).sum { |a, b| (a - b)**2 }
    private_class_method :find, :nearest_index, :distance
  end
  private_constant :Palette

  names = %i[black red green yellow blue magenta cyan white]
  Style::COLOURS = (names + names.map { |name| :"bright_#{name}" }).freeze
  Style::ATTRIBUTES = { bold: 1, dim: 2, italic: 3, underline: 4, reverse: 7, strike: 9 }.freeze
  Style::UNDERLINES = { double: "4:2", curly: "4:3", dotted: "4:4", dashed: "4:5" }.freeze
end
