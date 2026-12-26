# frozen_string_literal: true

require_relative "../ansi"
require_relative "node"

module Kudamono
  module Widgets
    # A block of text, wrapped and aligned.
    class Label < Node
      ALIGNMENTS = { left: 0, center: 0.5, right: 1 }.freeze
      # The values of `wrap:` that cut lines which don't fit.
      CUTS = %i[ellipsis middle].freeze

      def initialize(content, align: :left, wrap: true, **options)
        super(**options)
        content.is_a?(Array) ? take_spans(content) : take_text(content.to_s)
        @align = ALIGNMENTS.fetch(align.nil? ? :left : align) { raise ArgumentError, "unknown align #{align.inspect}" }
        @cut = wrap if CUTS.include?(wrap)
        if !@cut && (wrap.is_a?(Symbol) || wrap.is_a?(String))
          raise ArgumentError, "unknown wrap #{wrap.inspect}"
        end

        @wrap = !@cut && (wrap.nil? || wrap)
        # Wrapping is slow on long text, and the widget never changes.
        @lines = {}
        @wrapped = {}
      end

      private

      def take_text(text)
        @content = Width.clean(text)
        # Most text is its own clean form, which a comparison tells without allocating.
        @runs = Ansi.parse(text) if text != @content && Width.decode(text).match?(/[\e\u009B]/)
      end

      # Spans become runs like those of text with colours, so that all else is shared.
      def take_spans(spans)
        @runs = spans.flat_map { |span| span_runs(span) }
        @content = @runs.map(&:first).join
      end

      def span_runs(span)
        text, look = span.is_a?(Array) ? parts_of(span) : [span, {}]
        Ansi.parse(text.to_s).map { |piece, colours| [piece, look.merge(colours)] }
      end

      def parts_of(span)
        text, styles = span
        styles ||= {}
        return text, span_look(styles) if span.size.between?(1, 2) && !text.is_a?(Array) && styles.is_a?(Hash)

        raise ArgumentError, "a span is a text or [text, style hash], not #{span.inspect}"
      end

      # The one place where the style hash of a span turns into styles.
      def span_look(styles)
        unknown = styles.keys - Style.members
        raise ArgumentError, "unknown style #{unknown.map(&:inspect).join(", ")}" unless unknown.empty?

        Style.overrides(styles)
      end

      def content_width(max)
        @longest ||= lines.map { |line| Width.of(line) }.max || 0
        [@longest, max].min
      end

      def content_height(width) = lines(width).size

      def lines(width = nil)
        @lines[width] ||= @runs && width ? wrapped(width).flatten(1) : wrap(@content, width)
      end

      # The lines of each paragraph, for the looks to be found.
      def wrapped(width)
        @wrapped[width] ||= paragraphs.map { |pieces| wrap(pieces.map(&:first).join, width) }
      end

      def wrap(text, width)
        return Width.wrap(text, width) if width && @wrap

        text.empty? ? [""] : text.split("\n", -1)
      end

      def draw(canvas, rect)
        super
        all = lines(rect.width)
        rows = visible_rows(canvas, rect.y, rect.y + [rect.height, all.size].min)
        return draw_coloured(canvas, rect, rows) if @runs

        rows.each { |row| draw_line(canvas, rect, row, all[row - rect.y]) }
      end

      def draw_coloured(canvas, rect, rows)
        top = rect.y
        paragraphs.zip(wrapped(rect.width)) do |pieces, lines|
          break if top >= rows.end

          draw_paragraph(canvas, rect, rows, top, pieces, lines) if top + lines.size > rows.begin
          top += lines.size
        end
      end

      def draw_paragraph(canvas, rect, rows, top, pieces, lines)
        chars = pieces.flat_map { |text, overrides| text.each_char.map { |char| [char, overrides] } }
        lines.zip(looks(lines, chars)).each.with_index(top) do |(line, looks), row|
          draw_line(canvas, rect, row, line, looks) if rows.cover?(row)
        end
      end

      def draw_line(canvas, rect, row, line, looks = nil)
        line, looks = cut(line, looks, rect.width) if @cut
        line = Width.truncate(line, rect.width)
        x = rect.x + ((rect.width - Width.of(line)) * @align).floor
        return canvas.write(x, row, line, style) unless looks

        write_runs(canvas, x, row, line, looks)
      end

      # Cut after the looks are found, as they can't be found for what is cut.
      def cut(line, looks, columns)
        return line, looks if Width.fits?(line, columns)

        # Spaces at the end are not worth cutting anything for.
        line = Width.trim(line)
        looks &&= looks.first(line.size)
        head, tail = Width.elide(line, columns, middle: @cut == :middle)
        return line, looks unless head

        looks &&= cut_looks(looks, head, tail)
        ["#{head}\u2026#{tail}", looks]
      end

      # The "\u2026" looks like the cluster before it, or else the first one dropped.
      def cut_looks(looks, head, tail)
        before = head.size - (Width.clusters(head).to_a.last&.size || 0)
        looks.first(head.size) + [looks[before]] + looks.last(tail.size)
      end

      # The runs of each line of the text.
      def paragraphs
        @paragraphs ||= @runs.each_with_object([[]]) do |(text, overrides), paragraphs|
          text.split("\n", -1).each_with_index do |piece, index|
            paragraphs << [] if index.positive?
            paragraphs.last << [piece, overrides]
          end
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
        clusters = line.ascii_only? ? line.each_char : Width.clusters(line)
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
