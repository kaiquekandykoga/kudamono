# frozen_string_literal: true

module Kudamono
  # Measures and cuts text in terminal columns rather than characters.
  module Width
    # East Asian Wide and Fullwidth blocks; emoji come from the Unicode property.
    WIDE = [
      0x1100..0x115F, 0x2329..0x232A, 0x2630..0x2637, 0x268A..0x268F, 0x2E80..0x303E,
      0x3041..0x33FF, 0x3400..0x9FFF, 0xA000..0xA4CF, 0xA960..0xA97F, 0xAC00..0xD7A3, 0xF900..0xFAFF, 0xFE10..0xFE19,
      0xFE30..0xFE6F, 0xFF00..0xFF60, 0xFFE0..0xFFE6, 0x16FE0..0x18D1E, 0x18D80..0x18DF2,
      0x1AFF0..0x1B2FF, 0x1D300..0x1D356, 0x1D360..0x1D376, 0x1F200..0x1F2FF, 0x20000..0x2FFFD, 0x30000..0x3FFFD
    ].freeze
    # Not the format characters that are drawn, such as the Arabic number sign.
    ZERO = /[[\p{Mn}\p{Me}\p{Cf}\u1160-\u11FF]&&[^\u0600-\u0605\u06DD\u070F\u0890\u0891\u08E2\u{110BD}\u{110CD}]]/
    EMOJI_SEQUENCE = /\p{Emoji}\uFE0F|\p{Extended_Pictographic}.*\u200D|\A\p{Regional_Indicator}{2}/m

    UNSAFE_ASCII = /[\x00-\x09\x0B-\x1F\x7F]/
    # What an OSC and the other strings may hold. No ESC and none of the 8-bit characters
    # that start a string or end one, so that each search stops where the next could begin,
    # which keeps matching linear on hostile text.
    BODY = "\\e\\n\\u0090\\u0098\\u009C-\\u009F"
    private_constant :BODY
    # A whole escape sequence: CSI; OSC; a DCS, SOS, PM or APC string ended by ST; one
    # with intermediate bytes such as "\e(B"; or two bytes such as "\e7", whose second
    # is not one of the introducers. The first three also come as one 8-bit character in
    # place of ESC and a byte, and so does ST.
    SEQUENCE = Regexp.new([
      "(?:\\e\\[|\\u009B)[0-?]*[ -/]*[@-~]",
      "(?:\\e\\]|\\u009D)[^\\a#{BODY}]*(?:\\a|\\e\\\\|\\u009C)",
      "(?:\\e[PX^_]|[\\u0090\\u0098\\u009E\\u009F])[^#{BODY}]*(?:\\e\\\\|\\u009C)",
      "\\e(?:[ -/]+[0-~]|[0-OQ-WYZ\\\\`-~])"
    ].join("|"))
    # Characters that are each their own cluster and one column wide: Latin, Greek,
    # Cyrillic, punctuation, arrows, maths, box drawing and blocks.
    NARROW = /\A[\n\x20-\x7E\u00A0-\u00AC\u00AE-\u02FF\u0370-\u0482\u048A-\u052F\u1E00-\u1FFF\u2010-\u2027\u2030-\u205E\u20A0-\u20BF\u2190-\u22FF\u2500-\u25FC]*\z/
    # Widths of clusters longer than one byte, which are slow to work out.
    WIDTHS = {}
    MAX_CACHED_WIDTHS = 4096
    private_constant :WIDTHS, :MAX_CACHED_WIDTHS

    module_function

    def of(string)
      return string.size if narrow?(string)

      string.each_grapheme_cluster.sum { |cluster| of_cluster(cluster) }
    end

    def of_cluster(cluster)
      return 1 if cluster.bytesize == 1 # ASCII, by far the most common

      WIDTHS[cluster] || cache_width(cluster)
    end

    # Whether every character is one column, so that String#size is the width.
    def narrow?(string)
      return true if string.ascii_only?

      # Other encodings and broken strings would make match? raise.
      string.encoding == Encoding::UTF_8 && string.valid_encoding? && string.match?(NARROW)
    end

    def cache_width(cluster)
      width = measure(cluster)
      WIDTHS.clear if WIDTHS.size >= MAX_CACHED_WIDTHS
      WIDTHS[cluster] = width
    end

    def measure(cluster)
      return 2 if cluster.match?(EMOJI_SEQUENCE)

      cluster.each_char.sum { |char| of_char(char) }.clamp(0, 2)
    end

    def of_char(char)
      return 0 if char.match?(ZERO)
      return 2 if char.match?(/\p{Emoji_Presentation}/)

      code = char.ord
      range = WIDE.bsearch { |r| r.end >= code }
      range&.cover?(code) ? 2 : 1
    end

    # Makes any app value safe to draw: valid UTF-8 without escape sequences or control
    # characters.
    def clean(value)
      text = value.to_s
      # b returns a plain copy, so the caller's own string is never handed back.
      return text.b.force_encoding(Encoding::UTF_8) if text.ascii_only? && !text.match?(UNSAFE_ASCII)

      # Controls go last, so that nothing a removal joins together gets through.
      printable(decode(text).gsub(SEQUENCE, ""))
    end

    def decode(value)
      text = value.to_s
      text = text.dup.force_encoding(Encoding::UTF_8) if text.encoding == Encoding::BINARY
      text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace).scrub
    end

    # Decoded text without control characters.
    def printable(text)
      text.tr("\t\u2028\u2029", " \n\n").gsub(/[\u0000-\u0009\u000B-\u001F\u007F-\u009F]/, "")
    end

    def truncate(string, columns)
      text = clean(string)
      return text[0, columns.clamp(0, text.size)] if narrow?(text)

      used = 0
      text.each_grapheme_cluster.take_while { |c| (used += of_cluster(c)) <= columns }.join
    end

    def wrap(string, columns)
      return [] if columns <= 0

      clean(string).split("\n", -1).then { |lines| lines.empty? ? [""] : lines }
                   .flat_map { |line| wrap_line(line, columns) }
    end

    def wrap_line(line, columns)
      lines = []
      current = +""
      broken = false # by spaces that did not fit, once a word follows
      line.scan(/ +|[^ ]+/) do |token|
        # An invisible word stays where it is, even after a break.
        if (!broken || of(token).zero?) && of(current) + of(token) <= columns
          current << token
        elsif token.start_with?(" ")
          broken = !current.strip.empty?
        else
          lines << current.rstrip unless current.strip.empty?
          *full, current = chop(token, columns)
          lines.concat(full)
          broken = false
        end
      end
      lines << current.rstrip
    end

    # Cuts a single word into pieces that fit; clusters wider than a line are dropped.
    def chop(word, columns)
      word.each_grapheme_cluster.with_object([+""]) do |cluster, pieces|
        size = of_cluster(cluster)
        next if size > columns

        pieces << +"" if of(pieces.last) + size > columns
        pieces.last << cluster
      end
    end
  end
end
