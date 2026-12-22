# frozen_string_literal: true

require_relative "style"
require_relative "width"

module Kudamono
  # Reads the colours in a text. No sequence from the text is ever kept: only what
  # SGR ones ask for is, as Style members.
  module Ansi
    SPLIT = /(#{Width::SEQUENCE})/
    SGR = /\A(?:\e\[|\u009B)([0-9;:]*)m\z/
    NAMED = { 30 => [:fg, 0], 40 => [:bg, 0], 90 => [:fg, 8], 100 => [:bg, 8] }.flat_map do |base, (member, first)|
      (0..7).map { |n| [base + n, [member, Style::COLOURS[first + n]]] }
    end.to_h.freeze
    SET = { 1 => :bold, 2 => :dim, 3 => :italic, 4 => :underline, 21 => :underline, 7 => :reverse }.freeze
    DROP = { 22 => %i[bold dim], 23 => %i[italic], 24 => %i[underline], 27 => %i[reverse], 39 => %i[fg],
             49 => %i[bg] }.freeze
    # 58 is the underline colour, which Style has no member for.
    EXTENDED = { 38 => :fg, 48 => :bg, 58 => nil }.freeze
    # The sequences that save and restore the cursor, and with it the colours.
    SAVE = /\A(?:\e7|(?:\e\[|\u009B)s)\z/
    RESTORE = /\A(?:\e8|(?:\e\[|\u009B)u)\z/
    # The full and the soft reset.
    RESET = /\A(?:\ec|(?:\e\[|\u009B)!p)\z/
    private_constant :SPLIT, :SGR, :NAMED, :SET, :DROP, :EXTENDED, :SAVE, :RESTORE, :RESET

    module_function

    # Runs of `[text, overrides]`, whose texts join to `Width.clean(value)`.
    def parse(value)
      overrides = saved = {}.freeze
      Width.decode(value).split(SPLIT, -1).each_slice(2).filter_map do |text, sequence|
        text = Width.printable(text)
        run = [text, overrides] unless text.empty?
        overrides, saved = follow(sequence, overrides, saved) if sequence
        run
      end
    end

    # The colours in use and the saved ones, after a sequence.
    def follow(sequence, overrides, saved)
      case sequence
      when SAVE then [overrides, overrides]
      when RESTORE then [saved, saved]
      when RESET then [{}.freeze, {}.freeze]
      else [apply(overrides, sequence), saved]
      end
    end

    def apply(overrides, sequence)
      codes = sequence[SGR, 1] or return overrides

      state = overrides.dup
      params = codes.split(";", -1)
      params << "0" if params.empty?
      index = 0
      while index < params.size
        code, *sub = params[index].split(":", -1)
        index += 1
        code = code.to_s.empty? ? 0 : number(code)
        if EXTENDED.key?(code)
          index += extended(state, code, sub.empty? ? params[index, 4] : sub, colons: !sub.empty?)
        elsif sub.empty?
          select(state, code) if code
        elsif code == 4
          underline(state, sub.first)
        end
      end
      state.freeze
    end

    # Sets the colour that follows 38 or 48 and says how many params it took.
    def extended(state, code, args, colons:)
      mode, *values = args
      colour, taken = case mode
                      when "5" then [number(values[0]), 2]
                      when "2" then [hex(values[colons && values.size > 3 ? 1 : 0, 3]), 4]
                      end
      member = EXTENDED[code]
      state[member] = colour if member && colour
      colons ? 0 : [taken.to_i, args.size].min
    end

    # nil when missing or above 255, without converting a huge number first.
    def number(text)
      value = text.to_i if text&.match?(/\A0*\d{1,3}\z/)
      value if value && value <= 255
    end

    def hex(texts)
      values = texts.map { |text| number(text) }
      format("#%02x%02x%02x", *values) if values.size == 3 && values.all?
    end

    def select(state, code)
      if code.zero? then state.clear
      elsif SET.key?(code) then state[SET[code]] = true
      elsif DROP.key?(code) then DROP[code].each { |member| state.delete(member) }
      elsif NAMED.key?(code) then state.store(*NAMED[code])
      end
    end

    def underline(state, kind)
      case kind
      when "0" then state.delete(:underline)
      when /\A[1-5]\z/ then state[:underline] = true
      end
    end
  end
end
