# frozen_string_literal: true

module Kudamono
  # Measures and cuts text in terminal columns rather than characters.
  module Width
    # East Asian Wide and Fullwidth blocks; emoji come from the Unicode property.
    WIDE = [
      0x1100..0x115F, 0x2329..0x232A, 0x2630..0x2637, 0x268A..0x268F, 0x2E80..0x303E,
      0x3041..0x3247, 0x3250..0x33FF, 0x3400..0x9FFF, 0xA000..0xA4CF, 0xA960..0xA97F, 0xAC00..0xD7A3, 0xF900..0xFAFF, 0xFE10..0xFE19,
      0xFE30..0xFE6F, 0xFF00..0xFF60, 0xFFE0..0xFFE6, 0x16FE0..0x18D1E, 0x18D80..0x18DF2,
      0x1AFF0..0x1B2FF, 0x1D300..0x1D356, 0x1D360..0x1D376, 0x1F200..0x1F2FF,
      # Emoji too new for the Unicode tables of the oldest supported Ruby.
      0x1F6D8..0x1F6D8, 0x1FA89..0x1FA8A, 0x1FA8E..0x1FA8F, 0x1FABE..0x1FABE, 0x1FAC6..0x1FAC6, 0x1FAC8..0x1FAC8,
      0x1FACD..0x1FACD, 0x1FADC..0x1FADC, 0x1FADF..0x1FADF, 0x1FAE9..0x1FAEA, 0x1FAEF..0x1FAEF,
      0x20000..0x2FFFD, 0x30000..0x3FFFD
    ].freeze
    # Combining marks too new for the Unicode tables of the oldest supported Ruby.
    NEW_MARKS = "\\u0897\\u1ACF-\\u1ADD\\u1AE0-\\u1AEB\\u{10D69}-\\u{10D6D}\\u{10EFA}-\\u{10EFC}\\u{113BB}-\\u{113C0}" \
                "\\u{113CE}\\u{113D0}\\u{113D2}\\u{113E1}-\\u{113E2}\\u{11B60}\\u{11B62}-\\u{11B64}\\u{11B66}\\u{11F5A}" \
                "\\u{1611E}-\\u{16129}\\u{1612D}-\\u{1612F}\\u{1E5EE}-\\u{1E5EF}\\u{1E6E3}\\u{1E6E6}\\u{1E6EE}-\\u{1E6EF}" \
                "\\u{1E6F5}"
    private_constant :NEW_MARKS
    # Not the format characters that are drawn, such as the Arabic number sign, nor U+1171E,
    # a spacing mark that older Unicode tables class as non-spacing.
    ZERO = /[[\p{Mn}\p{Me}\p{Cf}\u1160-\u11FF\uD7B0-\uD7FB]&&[^\u0600-\u0605\u06DD\u070F\u0890\u0891\u08E2\u{110BD}\u{110CD}\u{1171E}]]|[#{NEW_MARKS}]/
    EMOJI_SEQUENCE = /\p{Emoji}\uFE0F|\p{Extended_Pictographic}.*\u200D|\A\p{Regional_Indicator}{2}/m

    UNSAFE_ASCII = /[\x00-\x09\x0B-\x1F\x7F]/
    # What an OSC and the other strings may hold. No ESC and none of the 8-bit characters
    # that start a string or end one, so that each search stops where the next could begin,
    # which keeps matching linear on hostile text.
    BODY = "\\e\\n\\u0090\\u0098\\u009C-\\u009F"
    private_constant :BODY
    # What tmux passes on to the terminal, with every ESC in it doubled. Not starting after
    # an ESC, or unfinished ones would each be searched through all that follow.
    TMUX = "(?<!\\e)\\ePtmux;(?:[^\\e\\n]|\\e\\e)*+\\e\\\\"
    private_constant :TMUX
    # A whole escape sequence: CSI; OSC; tmux's passthrough; a DCS, SOS, PM or APC string
    # ended by ST, as is the window title of tmux and screen; one with intermediate bytes
    # such as "\e(B"; or two bytes such as "\e7", whose second is not one of the
    # introducers. CSI, OSC and the strings also come as one 8-bit character in place of
    # ESC and a byte, and so does ST.
    SEQUENCE = Regexp.new([
      "(?:\\e\\[|\\u009B)[0-?]*[ -/]*[@-~]",
      "(?:\\e\\]|\\u009D)[^\\a#{BODY}]*(?:\\a|\\e\\\\|\\u009C)",
      TMUX,
      "(?:\\e[PX^_k]|[\\u0090\\u0098\\u009E\\u009F])[^#{BODY}]*(?:\\e\\\\|\\u009C)",
      "\\e(?:[ -/]+[0-~]|[0-OQ-WYZ\\\\`-~])"
    ].join("|"))
    CONTROLS = "\\u0000-\\u001F\\u007F-\\u009F"
    # What a backspace can print over: a character with its combining marks. Not starting
    # inside a run of marks, which would scan the run from each of them.
    MARKS = "\\p{Mn}\\p{Me}"
    PRINTED = "(?:[^#{CONTROLS}#{MARKS}]|(?<![#{MARKS}])[#{MARKS}])[#{MARKS}]*+"
    VISIBLE = "[^ #{CONTROLS}]"
    # Bold and underline as man prints them. A sequence is matched first, so that its last
    # byte is not taken for such a character. Wide characters take two backspaces.
    OVERSTRUCK = Regexp.new([
      "(?<sequence>#{SEQUENCE.source})",
      "__\\u0008\\u0008(?=(?<over>#{PRINTED}))",
      "(?<wide>#{PRINTED})\\u0008\\u0008(?:(?<rule>__)|(?=#{VISIBLE}))",
      # An underscore printed second rules the character, unless more is printed over both.
      "(?<ruled>(?!_)(?=#{VISIBLE})#{PRINTED})(?:\\u0008_)++(?=(?<again>\\u0008#{VISIBLE})?)",
      "#{PRINTED}\\u0008(?=#{VISIBLE})"
    ].join("|"))
    # Controls that are dropped from the text, so are not seen next to a carriage return.
    UNSEEN = "\\u0000-\\u0008\\u000D-\\u001F\\u007F-\\u0084\\u0086-\\u009F"
    BREAKS = "\\n\\v\\f\\u0085\\u2028\\u2029"
    SEEN = "[^#{UNSEEN}#{BREAKS}]"
    # A run of what is not seen. One at the start or after a break is matched apart, to be
    # left as it is, so the other ones come after something seen.
    RUN = "(?:#{SEQUENCE.source}|[#{UNSEEN}])"
    UNSEEN_RUN = Regexp.new("(?<kept>(?:[#{BREAKS}]|\\A#{RUN})#{RUN}*+)|#{RUN}++(?<seen>(?=#{SEEN}))?")
    # What a line is cleared with, between two carriage returns.
    CLEARING = /(?<=\r) ++(?=\r)/
    private_constant :CONTROLS, :MARKS, :PRINTED, :VISIBLE, :OVERSTRUCK, :UNSEEN, :BREAKS, :SEEN, :RUN, :UNSEEN_RUN,
                     :CLEARING
    # Characters that are each their own cluster and one column wide: Latin, Greek,
    # Cyrillic, punctuation, arrows, maths, box drawing and blocks.
    NARROW = /\A[\n\x20-\x7E\u00A0-\u00AC\u00AE-\u02FF\u0370-\u0482\u048A-\u052F\u1E00-\u1FFF\u2010-\u2027\u2030-\u205E\u20A0-\u20BF\u2190-\u22FF\u2500-\u25FC]*\z/
    # Spaces a line can break at: all of Unicode's except the no-break ones.
    SPACE = " \\u1680\\u2000-\\u2006\\u2008-\\u200A\\u205F\\u3000"
    # Words also end at a zero width space, which is there to allow a break.
    TOKENS = /[#{SPACE}]+|[^#{SPACE}\u200B]*\u200B|[^#{SPACE}\u200B]+/
    BLANK = /\A[#{SPACE}]*\z/
    SOLID = /[^#{SPACE}]/
    private_constant :SPACE, :TOKENS, :BLANK, :SOLID
    # Fullwidth punctuation is part of that writing, so that a Latin word next to it stays
    # whole. Not the round brackets, which are also set around Latin text without a space,
    # where the words stay whole.
    FULLWIDTH_MARKS = "\u3001-\u3003\u3008-\u3011\u3014-\u301F\u30FB\u30FC\uFF01-\uFF07\uFF0A-\uFF0F\uFF1A-\uFF20\uFF3B-\uFF40\uFF5B-\uFF65"
    # Writing without spaces between words, where a line can break at most characters,
    CJK = /[\p{Han}\p{Hiragana}\p{Katakana}#{FULLWIDTH_MARKS}]/
    # but not before punctuation and marks that belong to what they follow, nor after what
    # opens, nor next to a character that is there to prevent a break.
    GLUE = "\u00A0\u2007\u202F\u2060"
    # Iteration marks, halfwidth punctuation and small kana, units and the rarer brackets.
    MARKS_AFTER = "ゝゞヽヾゕゖㇰ-ㇿ｡､･｣ｰｧ-ｯ〜～％%℃℉°‰‱¢￠₧₶₻₾\u20C0′″·‧〟｠〙〗‼⁇⁈⁉‥〻゠゛゜‐–/／﹐﹑﹒﹔﹕﹖﹗﹚﹜﹞﹪\\-»›,.!?:;)\\]}"
    # Straight quotes may open or close, so a line neither ends nor starts at one.
    QUOTES = "\"'"
    NOT_FIRST = /\A[、。，．・：；？！ー々）」』】〕〉》］｝’”…〛〞ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ#{MARKS_AFTER}#{QUOTES}#{GLUE}]/
    # Every currency sign goes before its amount but these. U+20C1 is too new for Ruby's tables.
    NOT_LAST = /\A(?![¢￠₧₶₻₾\u20C0])(?:\p{Sc}|[\u20C1№（「『【〔〈《［｛‘“｢〝｟〘〚〖﹙﹛﹝«‹(\[{#{QUOTES}#{GLUE}])/
    private_constant :FULLWIDTH_MARKS, :CJK, :GLUE, :MARKS_AFTER, :QUOTES, :NOT_FIRST, :NOT_LAST
    # Widths of clusters longer than one byte, which are slow to work out.
    WIDTHS = {}
    MAX_CACHED_WIDTHS = 4096
    private_constant :WIDTHS, :MAX_CACHED_WIDTHS
    # What is one cluster and stays one however wide it adds up to.
    UNSPLIT = /\p{Extended_Pictographic}|\p{Regional_Indicator}|\p{Hangul}/
    private_constant :UNSPLIT

    module_function

    # The grapheme clusters of a text, as a terminal draws them: Unicode joins the
    # consonants of Indic scripts, which terminals draw each in its own column.
    def clusters(text)
      return enum_for(:clusters, text) unless block_given?

      text.each_grapheme_cluster do |cluster|
        next yield(cluster) unless joined?(cluster)

        parts(cluster).each { |part| yield part }
      end
    end

    def joined?(cluster)
      cluster.length > 1 && !cluster.match?(UNSPLIT) && cluster.each_char.sum { |char| of_char(char) } > 2
    end

    # Cut before each character that takes a column of its own.
    def parts(cluster)
      cluster.each_char.with_object([+""]) do |char, parts|
        parts << +"" unless parts.last.empty? || char.match?(/\p{M}/) || of_char(char).zero?
        parts.last << char
      end
    end

    def of(string)
      return string.size if narrow?(string)

      clusters(string).sum { |cluster| of_cluster(cluster) }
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
    # characters. A tab becomes a space, unless `tabs:` keeps it.
    def clean(value, tabs: false)
      text = value.to_s
      # b returns a plain copy, so the caller's own string is never handed back.
      return text.b.force_encoding(Encoding::UTF_8) if text.ascii_only? && !text.match?(UNSAFE_ASCII)

      # Controls go last, so that nothing a removal joins together gets through.
      printable(decode(text).gsub(SEQUENCE, ""), tabs: tabs)
    end

    def decode(value) = replayed(utf8(value.to_s))

    # Valid UTF-8, never changing the string given. Bytes in no usable encoding, such as
    # text read in the C locale, are taken to be UTF-8.
    def utf8(text)
      text = text.dup.force_encoding(Encoding::UTF_8) if [Encoding::BINARY, Encoding::US_ASCII].include?(text.encoding)
      text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace).scrub
    rescue Encoding::ConverterNotFoundError
      text.dup.force_encoding(Encoding::UTF_8).scrub
    end

    # Valid text with what a terminal would do with its movements done.
    def replayed(text) = return_lines(Motion.retype(overprint(Motion.erase(Motion.replay(text)))))

    def overprint(text) = text.include?("\b") ? text.gsub(OVERSTRUCK) { overstruck($~) } : text

    # What is left of an OVERSTRUCK match.
    def overstruck(match)
      if match[:sequence] then match[0]
      elsif match[:over] then of(match[:over]) == 2 ? "" : match[0]
      elsif match[:wide] then overstruck_wide(match)
      elsif match[:ruled] then match[:again] ? "" : match[:ruled]
      else ""
      end
    end

    def overstruck_wide(match)
      return match[0] unless of(match[:wide]) == 2

      match[:rule] ? match[:wide] : ""
    end

    # A carriage return between two things that are seen starts a new line, as what
    # follows would otherwise join what it was to print over.
    def return_lines(text)
      return text unless text.include?("\r")

      text.gsub(CLEARING, "").gsub(UNSEEN_RUN) { new_line?($~) ? "#{$&}\n" : $& }
    end

    def new_line?(match) = match[:seen] && match[0].gsub(SEQUENCE, "").include?("\r")

    # Decoded text without control characters.
    def printable(text, tabs: false)
      text = text.tr("\t", " ") unless tabs
      text.tr("\v\f\u0085\u2028\u2029", "\n\n\n\n\n").gsub(/[\u0000-\u0008\u000B-\u001F\u007F-\u009F]/, "")
    end

    def truncate(string, columns) = leading(clean(string), columns)

    # What to keep of a clean line, before and after a "\u2026", to fit it in `columns`;
    # nil if it fits as it is. With `middle:` the end is kept too, and has what the
    # start could not use of its half.
    def elide(line, columns, middle: false)
      return if fits?(line, columns)

      room = columns - 1
      return [trim(leading(line, room)), ""] unless middle

      head = leading(line, room - (room / 2))
      [head, trailing(line, room - of(head))]
    end

    # Stops as soon as the answer is known, however long the line.
    def fits?(line, columns)
      return line.size <= columns if narrow?(line)

      used = 0
      clusters(line) { |cluster| return false if (used += of_cluster(cluster)) > columns }
      true
    end

    # The whole clusters at the start of clean text that fit.
    def leading(text, columns)
      return text[0, columns.clamp(0, text.size)] if narrow?(text)

      used = 0
      clusters(text).take_while { |c| (used += of_cluster(c)) <= columns }.join
    end

    # The whole clusters at the end of clean text that fit.
    def trailing(text, columns)
      return text[text.size - columns.clamp(0, text.size)..] if narrow?(text)

      used = 0
      clusters(text).to_a.reverse_each.take_while { |c| (used += of_cluster(c)) <= columns }.reverse.join
    end

    # Without the spaces at its end. Found from there, which takes no backtracking.
    def trim(text) = text[0, (text.rindex(SOLID) || -1) + 1]

    def wrap(string, columns)
      return [] if columns <= 0

      clean(string).split("\n", -1).then { |lines| lines.empty? ? [""] : lines }
                   .flat_map { |line| wrap_line(line, columns) }
    end

    def wrap_line(line, columns)
      lines = []
      current = +""
      used = 0 # columns of current, kept as measuring it again for each word is quadratic
      broken = false # by spaces that did not fit, once a word follows
      tokens(line).each do |token|
        size = of(token)
        # An invisible word stays where it is, even after a break.
        if (!broken || size.zero?) && used + size <= columns
          current << token
          used += size
        elsif token.match?(BLANK)
          broken = !current.match?(BLANK)
        else
          lines << trim(current) unless current.match?(BLANK)
          *full, current = chop(token, columns)
          lines.concat(full)
          used = of(current)
          broken = false
        end
      end
      lines << current
    end

    # The words and the runs of spaces between them.
    def tokens(line)
      words = line.scan(TOKENS)
      return words unless line.match?(CJK)

      words.flat_map { |word| unbreakable_parts(word) }
    end

    # A word cut at each place where a line may break.
    def unbreakable_parts(word)
      return word unless word.match?(CJK)

      clusters(word).slice_when { |before, after| break_between?(before, after) }.map(&:join)
    end

    # Whether a line may break between two clusters that have no space between them.
    def break_between?(before, after)
      (before.match?(CJK) || after.match?(CJK)) && !before.match?(NOT_LAST) && !after.match?(NOT_FIRST)
    end

    # Cuts a single word into pieces that fit; clusters wider than a line are dropped.
    def chop(word, columns)
      used = 0
      clusters(word).with_object([+""]) do |cluster, pieces|
        size = of_cluster(cluster)
        next if size > columns

        if used + size > columns
          pieces << +""
          used = 0
        end
        pieces.last << cluster
        used += size
      end
    end
  end
end

require_relative "motion"
