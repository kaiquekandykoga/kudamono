# frozen_string_literal: true

module Kudamono
  # Incremental parser from terminal input bytes to keys: a String for printable
  # characters and a Symbol for everything else.
  class Keys
    CONTROL = {
      0x00 => :ctrl_space, 0x08 => :backspace, 0x09 => :tab, 0x0A => :enter, 0x0D => :enter, 0x7F => :backspace,
      0x1C => :ctrl_backslash, 0x1D => :ctrl_right_bracket, 0x1E => :ctrl_caret, 0x1F => :ctrl_underscore
    }.freeze
    # Final bytes shared by CSI (ESC [) and SS3 (ESC O) sequences.
    FINALS = {
      "A" => :up, "B" => :down, "C" => :right, "D" => :left, "H" => :home, "F" => :end,
      "P" => :f1, "Q" => :f2, "R" => :f3, "S" => :f4
    }.freeze
    # rxvt writes modified arrows in lower case: Shift after CSI, Ctrl after SS3.
    RXVT_ARROWS = { "a" => :up, "b" => :down, "c" => :right, "d" => :left }.freeze
    CSI = FINALS.merge(RXVT_ARROWS, "Z" => :shift_tab).freeze
    SS3 = FINALS.merge(RXVT_ARROWS, "M" => :enter, "I" => :tab).freeze
    # A numeric keypad in application mode, which only counts without modifiers.
    KEYPAD = ("p".."y").zip("0".."9").to_h.merge(
      "j" => "*", "k" => "+", "l" => ",", "m" => "-", "n" => ".", "o" => "/", "X" => "="
    ).freeze
    # The Linux console sends F1 to F5 as ESC [ [ letter.
    LINUX = { "A" => :f1, "B" => :f2, "C" => :f3, "D" => :f4, "E" => :f5 }.freeze
    # ESC [ number ~
    TILDE = {
      1 => :home, 2 => :insert, 3 => :delete, 4 => :end, 5 => :page_up, 6 => :page_down, 7 => :home,
      8 => :end, 11 => :f1, 12 => :f2, 13 => :f3, 14 => :f4, 15 => :f5, 17 => :f6, 18 => :f7,
      19 => :f8, 20 => :f9, 21 => :f10, 23 => :f11, 24 => :f12
    }.freeze
    # rxvt ends Shift+Delete and the like with "$", elsewhere a byte in the middle of a
    # sequence, so only one plain number may come before it.
    RXVT_SHIFTED = /\A\e\[(\d{1,2})\$/n
    # An SS3 key with modifiers, such as ESC O 2 P or ESC O 1 ; 5 A.
    MODIFIED_SS3 = /\A\eO\d{1,2}(?:;\d{1,2})?([A-Za-z])/n
    # A special key after one more ESC, which is how some terminals send Alt with it.
    ESC_PREFIXED = /\A\e\e(?:\[\[([A-E])|\[([\d;]{0,30})([A-Za-dh~$^@])|O(?:\d{1,2}(?:;\d{1,2})?)?([A-Za-d]))/n
    # A keypad key after one more ESC, which is Alt with it.
    ALT_KEYPAD = /\A\e\eO([j-yX])/n
    # The 8-bit forms of CSI and SS3, as a byte or in UTF-8.
    INTRODUCER = /\A\xC2?([\x8F\x9B])/n
    SEVEN_BIT = { "\x9B".b => "\e[", "\x8F".b => "\eO" }.freeze
    # Character codes of the keys that modifyOtherKeys and CSI u report by number, and
    # their names with Alt. Terminals use these to send Shift+Enter and the like.
    CODES = { 13 => :enter, 9 => :tab, 27 => :esc, 127 => :backspace, 8 => :backspace, 32 => " " }.freeze
    ALT_CODES = { enter: :alt_enter, tab: :alt_tab, backspace: :alt_backspace }.freeze
    # The control bytes that terminals send for Ctrl with these, as in kitty's table.
    LEGACY_CONTROL = {
      "2" => 0x00, "3" => 0x1B, "4" => 0x1C, "5" => 0x1D, "6" => 0x1E, "7" => 0x1F, "8" => 0x7F,
      "~" => 0x1E, "/" => 0x1F
    }.transform_keys(&:ord).freeze
    # ESC [ 27 ; modifiers ; code ~
    OTHER_KEY = /\A27;(\d+);(\d+)\z/
    # ESC [ code u, or ESC [ code ; modifiers u. The code may be followed by the
    # shifted and the base layout one, as in code:shifted:base. The kitty protocol may
    # add the code points of the text that the key typed.
    CSI_U = /\A(\d+)(?::(\d*))?(?::(\d*))?(?:;(\d*)(?:;([\d:]*))?)?\z/
    # The kitty protocol may follow the modifiers with the type of the event.
    EVENT = /\A([\d:]*;\d*):([123])((?:;[\d:]*)?)\z/
    RELEASE = "3"
    # The codes of the numeric keypad in the kitty protocol, from 57399 on: the code of
    # the character or of the key that each stands for, or else its name.
    KITTY_KEYPAD = [
      *[*"0".."9", ".", "/", "*", "-", "+"].map(&:ord), 13, "=".ord, ",".ord,
      :left, :right, :up, :down, :page_up, :page_down, :home, :end, :insert, :delete
    ].each.with_index(57399).to_h { |key, code| [code, key] }.freeze
    # The modifiers are sent as one more than this bit mask.
    SHIFT = 1
    ALT = 2
    CTRL = 4
    # Super, hyper and meta: a character key held with one of these types nothing.
    COMMAND = 8 | 16 | 32
    LONGEST_SEQUENCE = 32
    # An OSC, or a DCS, SOS, PM or APC string: a late reply to a question that an earlier
    # program asked. Only a whole one, so that Alt+] and Alt+P are keys at once.
    STRING_REPLY = /\A\e(?:\][^\x00-\x1F\x7F]*(?:\a|\e\\)|[PX^_][^\x00-\x1F\x7F]*\e\\)/n
    # The start of such a reply, whose rest is in a later read: an OSC with its number, a
    # DCS up to the byte that says what it answers, or a kitty graphics APC. It may
    # end in the ESC of the terminator.
    UNFINISHED_REPLY = /\A\e(?:\]\d+;|P[\d;]*[+$>!|]|_G)[^\x00-\x1F\x7F]*\e?\z/n
    # So that a reply or a sequence that never ends is not held for ever.
    LONGEST_REPLY = 4096
    # What a terminal puts around pasted text once asked to.
    PASTE_START = "\e[200~"
    PASTE_END = "\e[201~"

    # Text pasted into the terminal.
    Paste = Data.define(:text)

    def initialize
      @buffer = +"".b
      # While pasting, where the end marker could start; nil otherwise.
      @searched = nil
    end

    def feed(bytes)
      @buffer << bytes.b
      keys = []
      while (size, key = pasting? ? paste : parse)
        @buffer = @buffer.byteslice(size..)
        keys << key if key
      end
      keys
    end

    # Also true of an 8-bit introducer, which waits like the ESC of its 7-bit form.
    def pending_escape? = !pasting? && (@buffer.start_with?("\e") || INTRODUCER.match?(@buffer))

    def pasting? = !@searched.nil?

    # Whether `bytes`, read next, could be more of the marker that ends a paste.
    def continues_paste_end?(bytes) = PASTE_END.b.start_with?(partial_end + bytes.b)

    # Called when input pauses: a waiting ESC was a key press, not a prefix, and
    # an unfinished paste has lost its end marker.
    def flush
      return [cut_paste] if pasting?
      return [] unless pending_escape?

      pending = @buffer
      @buffer = +"".b
      case pending
      when INTRODUCER then []
      when "\e[" then [:"alt_["]
      when "\eO" then [:alt_O]
      when /\A\e[\[O]/n, UNFINISHED_REPLY then []
      else [:esc, *feed(pending.byteslice(1..))]
      end
    end

    private

    # Returns [bytes used, key or nil], or nil when more bytes are needed.
    def parse
      byte = @buffer.getbyte(0) or return
      found = INTRODUCER.match(@buffer) and return introduced(found)

      byte == 0x1B ? escape : control(byte) || character
    end

    # Rewrites an 8-bit introducer to its 7-bit form and goes on, or else drops it. A
    # lowercase final of rxvt does not count, as a stray C1 character may precede one.
    def introduced(found)
      size = found[0].bytesize
      byte = @buffer.getbyte(size) or return
      return [size, nil] unless byte.between?(0x30, 0x7E) && !RXVT_ARROWS.key?(byte.chr)

      @buffer = SEVEN_BIT[found[1]].b + @buffer.byteslice(size..)
      parse
    end

    def escape
      case @buffer.getbyte(1)
      when nil then nil
      when 0x1B then prefixed || [1, :esc]
      when "[".ord then csi
      when "O".ord then ss3
      else string_reply || (alt unless unfinished_reply?)
      end
    end

    # Only a whole sequence of a known key, so that nothing else is changed. It is
    # looked up without `csi_key`, which would start a paste.
    def prefixed
      keypad = ALT_KEYPAD.match(@buffer) and return [keypad[0].bytesize, :"alt_#{KEYPAD[keypad[1]]}"]

      found = ESC_PREFIXED.match(@buffer) or return
      linux_final, params, final, ss3_final = found.captures
      key = LINUX[linux_final] || (ss3_final ? SS3[ss3_final] : special(params, final))
      [found[0].bytesize, key] if key
    end

    def csi
      return linux if @buffer.getbyte(2) == "[".ord

      return mouse if @buffer.getbyte(2) == "M".ord

      shifted = rxvt_shifted and return shifted

      params = @buffer.byteslice(2..)[/\A[\x20-\x3F]*/n]
      size = params.bytesize + 2
      final = @buffer.getbyte(size)
      return shorten(size) unless final
      # Without parameters nothing of a sequence has come: it was Alt+[.
      return params.empty? ? [2, :"alt_["] : [size, nil] unless final.between?(0x40, 0x7E)

      [size + 1, (csi_key(params, final.chr) unless size > LONGEST_SEQUENCE)]
    end

    # Keeps of an endless sequence only enough to still be overlong, so that its final
    # byte goes with it and it is not scanned from its start again and again.
    def shorten(size)
      @buffer = @buffer.byteslice(0, LONGEST_SEQUENCE + 1) if size > LONGEST_REPLY
      nil
    end

    def csi_key(params, final)
      found = EVENT.match(params)
      return if found && found[2] == RELEASE

      params = found[1] + found[3] if found
      # Only CSI u has alternate codes.
      return unless params.match?(final == "u" ? /\A[\d:;]*\z/ : /\A[\d;]*\z/)
      return start_paste if "\e[#{params}#{final}" == PASTE_START

      special(params, final)
    end

    def special(params, final)
      case final
      when "~" then tilde(params)
      when "u" then csi_u(params)
      when "$", "^", "@" then TILDE[params.to_i] if params.match?(/\A\d+\z/)
      # st sends Delete as a bare CSI P, which others never send for F1.
      when "P" then params.empty? ? :delete : CSI[final]
      when "h" then :insert if params == "4" # st again
      # Two numbers that do not start with 1 report where the cursor is.
      when "R" then CSI[final] unless params.match?(/\A(?!1;)\d+;\d+\z/)
      else CSI[final]
      end
    end

    def tilde(params)
      found = OTHER_KEY.match(params) or return TILDE[params.to_i]
      numbered(found[2].to_i, held_keys(found[1].to_i))
    end

    def csi_u(params)
      found = CSI_U.match(params) or return
      code, shifted, base, modifiers, points = found.captures
      held = held_keys(modifiers.to_i)
      text = text_of(points.to_s) or return
      return text unless text.empty? || held.anybits?(ALT | CTRL | COMMAND)

      code = shifted if held.anybits?(SHIFT) && !shifted.to_s.empty?
      code = base if layout_fallback?(code.to_i, base.to_s, held)
      kitty_key(code.to_i, held)
    end

    # A letter of a non-Latin layout has no control byte, so Ctrl goes by the key that
    # is in its place on the base layout.
    def layout_fallback?(code, base, held)
      held.anybits?(CTRL) && !base.empty? && !CODES.key?(code) && !control_byte(code, held)
    end

    # nil if any of the code points is no character to type.
    def text_of(points)
      chars = points.split(":").map { |point| point.to_i == 32 ? " " : printable(point.to_i) }
      chars.join if chars.all?
    end

    def kitty_key(code, held)
      key = KITTY_KEYPAD.fetch(code, code)
      key.is_a?(Symbol) ? key : numbered(key, held)
    end

    def held_keys(modifiers) = [modifiers - 1, 0].max

    def numbered(code, held)
      key = CODES[code]
      return named(key, held) if key && key != " "

      character_key(code, held) unless held.anybits?(COMMAND)
    end

    def character_key(code, held)
      return control_key(code, held) if held.anybits?(CTRL)

      char = code == 32 ? " " : printable(code) or return
      char = shifted_letter(char) if held.anybits?(SHIFT)
      return char unless held.anybits?(ALT)

      char == " " ? :alt_space : :"alt_#{char}"
    end

    # Printable ASCII, or Unicode from U+00A0 without surrogates and the private use
    # area, where terminals number the keys that have no character.
    def printable(code)
      ranges = [0x21..0x7E, 0xA0..0xD7FF, 0xF900..0x10FFFF]
      code.chr(Encoding::UTF_8) if ranges.any? { |range| range.cover?(code) }
    end

    # A letter such as "ß", which has no single capital, stays as it is.
    def shifted_letter(char)
      capital = char.upcase
      capital.length == 1 ? capital : char
    end

    def named(key, held)
      return :shift_tab if key == :tab && held.anybits?(SHIFT)

      held.anybits?(ALT) ? ALT_CODES.fetch(key, key) : key
    end

    # The key that the byte sent for Ctrl with this character stands for.
    def control_key(code, held)
      byte = control_byte(code, held) or return
      # The byte of Escape, as for Ctrl+[, is no `control` byte.
      return :esc if byte == 0x1B

      key = control(byte).last
      held.anybits?(ALT) ? :"alt_#{key}" : key
    end

    def control_byte(code, held)
      # Shift with minus is the underscore of a US keyboard.
      return 0x1F if code == "-".ord && held.anybits?(SHIFT)

      LEGACY_CONTROL.fetch(code) do
        code & 0x1F if code == 32 || code.between?(64, 95) || code.between?(97, 122)
      end
    end

    def rxvt_shifted
      found = RXVT_SHIFTED.match(@buffer) or return
      key = TILDE[found[1].to_i]
      [found[0].bytesize, key] if key
    end

    def start_paste
      @searched = 0
      nil
    end

    # Like `parse`, for the text up to the end of a paste. Each byte is searched
    # about once, however many pieces the paste arrives in.
    def paste
      at = @buffer.index(PASTE_END, @searched)
      unless at
        @searched = [@buffer.bytesize - PASTE_END.bytesize + 1, 0].max
        return
      end

      @searched = nil
      [at + PASTE_END.bytesize, as_paste(@buffer.byteslice(0, at))]
    end

    # Ends a paste without its end marker, of which a part may have arrived.
    def cut_paste
      text = @buffer.byteslice(0, @buffer.bytesize - partial_end.bytesize)
      @buffer = +"".b
      @searched = nil
      as_paste(text)
    end

    # As much of the end marker as the buffer ends with, maybe nothing.
    def partial_end
      size = (PASTE_END.bytesize - 1).downto(1).find { |n| @buffer.end_with?(PASTE_END.byteslice(0, n)) }
      PASTE_END.byteslice(0, size.to_i).b
    end

    def as_paste(bytes)
      Paste.new(bytes.force_encoding(Encoding::UTF_8).scrub.gsub(/\r\n?/, "\n"))
    end

    def linux
      final = @buffer.byteslice(3, 1)
      return if final.empty?

      key = LINUX[final]
      [key ? 4 : 3, key]
    end

    # An X10 mouse report, left on by a program that crashed: three bytes follow.
    def mouse
      [6, nil] if @buffer.bytesize >= 6
    end

    def ss3
      final = @buffer.getbyte(2) or return
      modified = MODIFIED_SS3.match(@buffer)
      return [modified[0].bytesize, SS3[modified[1]]] if modified && SS3.key?(modified[1])
      return [2, :alt_O] unless final.between?(0x40, 0x7E)

      [3, SS3[final.chr] || KEYPAD[final.chr]]
    end

    def string_reply
      found = STRING_REPLY.match(@buffer) or return
      [found[0].bytesize, nil]
    end

    def unfinished_reply?
      @buffer.bytesize <= LONGEST_REPLY && UNFINISHED_REPLY.match?(@buffer)
    end

    def alt
      byte = @buffer.getbyte(1)
      size, key = control(byte) || character(1)
      return unless size
      return [1, :esc] unless key

      [size + 1, :"alt_#{key == " " ? "space" : key}"]
    end

    def control(byte)
      return [1, CONTROL[byte]] if CONTROL.key?(byte)

      [1, :"ctrl_#{(byte + 96).chr}"] if byte.between?(1, 26)
    end

    def character(offset = 0)
      lead = @buffer.getbyte(offset)
      size = case lead
             when 0x20..0x7E then 1
             when 0xC2..0xDF then 2
             when 0xE0..0xEF then 3
             when 0xF0..0xF4 then 4
             end
      return [1, nil] unless size

      bytes = @buffer.byteslice(offset, size)
      return [1, nil] unless bytes.bytes.drop(1).all? { |b| b.between?(0x80, 0xBF) }
      return if bytes.bytesize < size

      char = bytes.force_encoding(Encoding::UTF_8)
      return [1, nil] unless char.valid_encoding?

      [size, (char unless char.ord.between?(0x80, 0x9F))]
    end
  end
end
