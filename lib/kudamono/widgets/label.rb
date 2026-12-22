# frozen_string_literal: true

require_relative "../ansi"
require_relative "node"

module Kudamono
  module Widgets
    # A block of text, wrapped and aligned.
    class Label < Node
      ALIGNMENTS = { left: 0, center: 0.5, right: 1 }.freeze

      def initialize(content, align: :left, wrap: true, **options)
        super(**options)
        text = content.to_s
        @content = Width.clean(text)
        # Most text is its own clean form, which a comparison tells without allocating.
        @runs = Ansi.parse(text) if text != @content && Width.decode(text).match?(/[\e\u009B]/)
        @align = ALIGNMENTS.fetch(align.nil? ? :left : align) { raise ArgumentError, "unknown align #{align.inspect}" }
        @wrap = wrap
      end

      private

      def content_width(max) = [lines.map { |line| Width.of(line) }.max || 0, max].min
      def content_height(width) = lines(width).size

      def lines(width = nil, text = @content)
        return Width.wrap(text, width) if width && @wrap

        text.empty? ? [""] : text.split("\n", -1)
      end

      def draw(canvas, rect)
        super
        coloured, looks = coloured_lines(rect.width) if @runs
        (coloured || lines(rect.width)).each_with_index do |line, row|
          line = Width.truncate(line, rect.width)
          x = rect.x + ((rect.width - Width.of(line)) * @align).floor
          next canvas.write(x, rect.y + row, line, style) unless looks

          write_runs(canvas, x, rect.y + row, line, looks[row])
        end
      end

      # The lines to draw, and the overrides of each of their characters.
      def coloured_lines(width)
        parts = paragraphs.map do |chars|
          wrapped = lines(width, chars.map(&:first).join)
          [wrapped, looks(wrapped, chars)]
        end
        parts.transpose.map { |halves| halves.flatten(1) }
      end

      # The characters of each line of the text, with their overrides.
      def paragraphs
        @paragraphs ||= @runs.each_with_object([[]]) do |(text, overrides), paragraphs|
          text.each_char { |char| char == "\n" ? paragraphs << [] : paragraphs.last << [char, overrides] }
        end
      end

      # A line is what is left of its paragraph after wrapping drops some characters.
      def looks(lines, chars)
        at = 0
        lines.map do |line|
          line.each_char.map do |char|
            at += 1 until chars[at].first == char
            chars[(at += 1) - 1].last
          end
        end
      end

      # A cluster has the colour it starts with, so it is never cut in two.
      def write_runs(canvas, x, y, line, looks)
        at = 0
        # Without CR, which clean removes, ASCII has a cluster per character.
        clusters = line.ascii_only? ? line.each_char : line.each_grapheme_cluster
        runs = clusters.chunk do |cluster|
          look = looks[at]
          at += cluster.size
          look
        end
        runs.each do |look, same|
          piece = same.join
          canvas.write(x, y, piece, look_on_style(look))
          x += Width.of(piece)
        end
      end

      # A reverse from the text flips the label's own, or it would not be seen.
      def look_on_style(look)
        look[:reverse] ? style.with(**look, reverse: !style.reverse) : style.with(**look)
      end
    end
  end
end
