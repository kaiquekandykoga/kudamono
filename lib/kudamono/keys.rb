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
    # st's modified editing keys, as parameters and final byte.
    ST = { "2J" => :home, "J" => :end, "K" => :end, "4l" => :insert, "L" => :insert, "2K" => :delete }.freeze
    # rxvt ends Shift+Delete and the like with "$", elsewhere a byte in the middle of a
    # sequence, so only one plain number may come before it.
    RXVT_SHIFTED = /\A\e\[(\d{1,2})\$/n
    # An SS3 key with modifiers, such as ESC O 2 P or ESC O 1 ; 5 A.
    MODIFIED_SS3 = /\A\eO(?:\d{1,2};)?(\d{1,2})([A-Za-z])/n
    # A special key after one more ESC, which is how some terminals send Alt with it.
    ESC_PREFIXED = /\A\e\e(?:\[\[([A-E])|\[([\d;]{0,30})([A-Za-dh~$^@])|O(?:(?:\d{1,2};)?(\d{1,2}))?([A-Za-d]))/n
    # A keypad key after one more ESC, which is Alt with it.
    ALT_KEYPAD = /\A\e\eO([j-yX])/n
    # The 8-bit forms of CSI and SS3, as a byte or in UTF-8.
    INTRODUCER = /\A\xC2?([\x8F\x9B])/n
    SEVEN_BIT = { "\x9B".b => "\e[", "\x8F".b => "\eO" }.freeze
    # Character codes of the keys that modifyOtherKeys and CSI u report by number.
    # Terminals use these to send Shift+Enter and the like.
    CODES = { 13 => :enter, 9 => :tab, 27 => :esc, 127 => :backspace, 8 => :backspace, 32 => " " }.freeze
    # The control bytes that terminals send for Ctrl with these, as in kitty's table.
    LEGACY_CONTROL = {
      "2" => 0x00, "3" => 0x1B, "4" => 0x1C, "5" => 0x1D, "6" => 0x1E, "7" => 0x1F, "8" => 0x7F,
      "~" => 0x1E, "/" => 0x1F, "?" => 0x7F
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
    # What the last byte of an rxvt editing key says is held.
    RXVT_FINALS = { "$" => SHIFT, "^" => CTRL, "@" => CTRL | SHIFT }.freeze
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
    # The same two with the 8-bit form of the introducer, as a byte or in UTF-8, which
    # may also end in the 8-bit string terminator. The text stops at another such
    # introducer, so that a run of them is not searched to its end from each one.
    C1_REPLY = /\A(\xC2?\x9D)(?:(?!\1)[^\x00-\x1F\x7F])*?(?:\a|\e\\|\xC2?\x9C)|
                \A(\xC2?[\x90\x98\x9E\x9F])(?:(?!\2)[^\x00-\x1F\x7F])*?(?:\e\\|\xC2?\x9C)/xn
    UNFINISHED_C1 = /\A(\xC2?(?:\x9D(?=\d+;)|\x90(?=[\d;]*[+$>!|])|\x9F(?=G)))(?:(?!\1)[^\x00-\x1F\x7F])*\e?\z/n
    # The answer to OSC 11, the one reply that is not dropped, with its red, green and
    # blue in hex.
    BACKGROUND_REPLY = %r{\A(?:\e\]|\xC2?\x9D)11;rgba?:(\h{1,4})/(\h{1,4})/(\h{1,4})(?:/\h{1,4})?
                          (?:\a|\e\\|\xC2?\x9C)\z}xn
    private_constant :BACKGROUND_REPLY
    # The parameters of CSI ? 997 ; scheme n.
    COLOUR_SCHEME = /\A\?997;([12])\z/
    private_constant :COLOUR_SCHEME
    # So that a reply or a sequence that never ends is not held for ever.
    LONGEST_REPLY = 4096
    # In bytes, far more than any emoji takes; endless accents are not joined for ever.
    LONGEST_CLUSTER = 128
    # What a terminal puts around pasted text once asked to.
    PASTE_START = "\e[200~"
    PASTE_END = "\e[201~"
    # As much of the start marker as is no key by itself.
    HALF_PASTE_STARTS = ["\e[20", "\e[200"].freeze
    private_constant :HALF_PASTE_STARTS

    # Text pasted into the terminal.
    Paste = Data.define(:text)

    # What the terminal says about its background colour, when it was asked.
    Background = Data.define(:light)

    # The terminal's window got or lost the focus, once asked to say so.
    Window = Data.define(:focused)

    # A click, a drag, a move or a turn of the wheel at a cell, counted from 0.
    Mouse = Data.define(:action, :x, :y)

    # ESC [ < button ; column ; row, then M for a press and m for a release.
    SGR_MOUSE = /\A<(\d{1,3});(\d{1,5});(\d{1,5})\z/
    # The buttons and the wheel, also turned sideways, and motion with the left button
    # (32) or none (35); other buttons are none.
    MOUSE_BUTTONS = {
      0 => :click, 1 => :middle_click, 2 => :right_click, 32 => :drag, 35 => :move,
      64 => :up, 65 => :down, 66 => :left, 67 => :right
    }.freeze
    # The bits of the button that say which modifiers are held.
    MOUSE_HELD = 4 | 8 | 16
    # Further out than any screen, so a report there is garbled.
    FARTHEST_CELL = 10_000
    private_constant :SGR_MOUSE, :MOUSE_BUTTONS, :MOUSE_HELD, :FARTHEST_CELL

    CONTROL_NAMES = ("a".."z").map { |letter| :"ctrl_#{letter}" } | CONTROL.values.grep(/\Actrl_/)
    # The symbols for keys without Alt, and those that Alt goes with besides characters.
    PLAIN_NAMES = (CSI.values | TILDE.values | CONTROL_NAMES | %i[enter tab backspace esc]).freeze
    ALT_NAMES = (CONTROL_NAMES | %i[enter tab backspace space]).freeze
    private_constant :CONTROL_NAMES, :PLAIN_NAMES, :ALT_NAMES
    # The keys that are named with every modifier held with them.
    SPECIAL = [
      *%i[up down left right home end page_up page_down insert delete enter backspace esc tab],
      *(1..12).map { |number| :"f#{number}" }
    ].freeze
    MODIFIED = /\A(alt_)?(ctrl_)?(shift_)?(#{SPECIAL.join("|")})\z/
    private_constant :SPECIAL, :MODIFIED

    # The key with these modifiers too, if it is a special one.
    def self.modified(key, held)
      found = key.is_a?(Symbol) && MODIFIED.match(key.name) or return key

      alt = "alt_" if found[1] || held.anybits?(ALT)
      ctrl = "ctrl_" if found[2] || held.anybits?(CTRL)
      shift = "shift_" if found[3] || held.anybits?(SHIFT)
      :"#{alt}#{ctrl}#{shift}#{found[4]}"
    end

    # What a key with modifiers falls back to when nothing takes it: the key that
    # it would be without the modifiers that have no other name. nil if it has none.
    def self.plain(key)
      found = key.is_a?(Symbol) && MODIFIED.match(key.name) or return

      base = found[4].to_sym
      plain = if base == :tab && found[3] then :shift_tab
              elsif found[1] && %i[enter tab backspace].include?(base) then :"alt_#{base}"
              else base
              end
      plain unless plain == key
    end

    # Whether the parser can give this symbol.
    def self.name?(key)
      return true if MODIFIED.match?(key.name)

      base = key.name.delete_prefix("alt_")
      return PLAIN_NAMES.include?(key) if base == key.name

      base.grapheme_clusters.size == 1 || ALT_NAMES.include?(base.to_sym)
    end

    # `kitty:` says that the terminal was asked for the kitty keyboard protocol.
    def initialize(kitty: false)
      @kitty = kitty
      @buffer = +"".b
      # While pasting, where the end marker could start; nil otherwise.
      @searched = nil
      # The 8-bit introducer of the sequence being parsed, which is rewritten.
      @introducer = nil
      # Whether the input paused inside a paste start marker, which is kept.
      @stalled = false
      # The markers that can end the paste.
      @paste_ends = [PASTE_END.b]
    end

    def feed(bytes)
      resume_stalled(bytes.b) if @stalled
      @buffer << bytes.b
      keys = []
      while (size, key = pasting? ? paste : parse)
        @buffer = @buffer.byteslice(size..)
        @introducer = nil
        add(keys, key) if key
      end
      keys
    end

    # Also true of an 8-bit introducer, which waits like the ESC of its 7-bit form.
    def pending_escape?
      !pasting? && (@buffer.start_with?("\e") || INTRODUCER.match?(@buffer) || UNFINISHED_C1.match?(@buffer))
    end

    def pasting? = !@searched.nil?

    # Whether `bytes`, read next, could be more of the marker that ends a paste.
    def continues_paste_end?(bytes)
      started = partial_end + bytes.b
      @paste_ends.any? { |marker| marker.start_with?(started) }
    end

    # Called when input pauses: a waiting ESC was a key press, not a prefix, and
    # an unfinished paste has lost its end marker.
    def flush
      return [cut_paste] if pasting?
      return [] unless pending_escape?
      return stall if HALF_PASTE_STARTS.include?(@buffer)

      pending = @buffer
      @buffer = +"".b
      case pending
      when INTRODUCER, UNFINISHED_C1 then []
      when "\e[" then [:"alt_["]
      when "\eO" then [:alt_O]
      # The start of an X10 mouse report, or else st's Delete.
      when "\e[M" then [:delete]
      when /\A\e[\[O]/n, UNFINISHED_REPLY then []
      else [:esc, *feed(pending.byteslice(1..))]
      end
    end

    private

    # Keys aren't named by these bytes, so they wait, however long, for the rest.
    def stall
      @stalled = true
      []
    end

    # Drops the half marker if `bytes` don't go on with it, so that they are read
    # as they would be without it.
    def resume_stalled(bytes)
      @stalled = false
      joined = @buffer + bytes
      marker = PASTE_START.b
      return if joined.start_with?(marker) || marker.start_with?(joined)

      @buffer = +"".b
      @introducer = nil
    end

    # A character of several code points, such as a flag or a letter with its accent,
    # comes in one read and is one key.
    def add(keys, key)
      joined = join(keys.last, key)
      joined ? keys[-1] = joined : keys << key
    end

    def join(previous, key)
      return unless key.is_a?(String) && !key.ascii_only?

      case previous
      when String then cluster_of(previous, key)
      when Symbol then alt_cluster(previous, key)
      end
    end

    def alt_cluster(previous, key)
      char = previous.name.delete_prefix("alt_")
      return if char == previous.name

      text = cluster_of(char, key) and :"alt_#{text}"
    end

    # The two as one character, if that is what they are.
    def cluster_of(start, rest)
      return if start.bytesize >= LONGEST_CLUSTER

      text = start + rest
      text.unicode_normalize(:nfc) if text.grapheme_clusters.size == 1
    end

    # Returns [bytes used, key or nil], or nil when more bytes are needed.
    def parse
      byte = @buffer.getbyte(0) or return
      found = INTRODUCER.match(@buffer) and return introduced(found)

      return escape if byte == 0x1B

      string_reply(C1_REPLY) || control(byte) || (character unless unfinished_reply?(UNFINISHED_C1))
    end

    # Rewrites an 8-bit introducer to its 7-bit form and goes on, or else drops it. A
    # lowercase final of rxvt does not count, as a stray C1 character may precede one.
    def introduced(found)
      size = found[0].bytesize
      byte = @buffer.getbyte(size) or return
      return [size, nil] unless byte.between?(0x30, 0x7E) && !RXVT_ARROWS.key?(byte.chr)

      @introducer = found[0]
      @buffer = SEVEN_BIT[found[1]].b + @buffer.byteslice(size..)
      parse
    end

    def escape
      case @buffer.getbyte(1)
      when nil then nil
      when 0x1B then prefixed || [1, :esc]
      when "[".ord then csi
      when "O".ord then ss3
      else string_reply(STRING_REPLY) || (alt unless unfinished_reply?(UNFINISHED_REPLY))
      end
    end

    # Only a whole sequence of a known key, so that nothing else is changed. It is
    # looked up without `csi_key`, which would start a paste.
    def prefixed
      keypad = ALT_KEYPAD.match(@buffer) and return [keypad[0].bytesize, :"alt_#{KEYPAD[keypad[1]]}"]

      found = ESC_PREFIXED.match(@buffer) or return
      linux_final, params, final, ss3_held, ss3_final = found.captures
      key = LINUX[linux_final] ||
            (ss3_final ? ss3_key(ss3_final, held_keys(ss3_held.to_i)) : special(params, final))
      [found[0].bytesize, Keys.modified(key, ALT)] if key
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

      # The text of a kitty event can be long.
      limit = final.chr == "u" ? LONGEST_REPLY : LONGEST_SEQUENCE
      [size + 1, (csi_key(params, final.chr) unless size > limit)]
    end

    # Puts in place of an endless sequence a short one that is still overlong and no
    # key, so that its final byte goes with it and it is not scanned again and again.
    def shorten(size)
      @buffer = "\e[#{"?" * LONGEST_SEQUENCE}".b if size > LONGEST_REPLY
      nil
    end

    def csi_key(params, final)
      return mouse_report(params, final) if params.start_with?("<")
      return colour_scheme(params) if final == "n" && params.start_with?("?")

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
      when "$", "^", "@" then rxvt_modified(params, RXVT_FINALS[final])
      # st sends Delete as a bare CSI P, which is F1 only under the kitty protocol.
      when "P" then params.empty? && !@kitty ? :delete : csi_final(params, final)
      when "h" then :insert if params == "4" # st again
      when "I", "O" then window_or_tab(params, final)
      # Two numbers that do not start with 1 report where the cursor is.
      when "R" then csi_final(params, final) unless params.match?(/\A(?!1;)\d+;\d+\z/)
      else csi_final(params, final) || ST["#{params}#{final}"]
      end
    end

    # A bare CSI I or O is a window report; with parameters, CSI I is mintty's Ctrl+Tab.
    def window_or_tab(params, final)
      return Window.new(final == "I") if params.empty?

      Keys.modified(:tab, held_in(params)) if final == "I" && params.match?(/\A1;[2-8]\z/)
    end

    def csi_final(params, final)
      shift = RXVT_ARROWS.key?(final) ? SHIFT : 0
      Keys.modified(CSI[final], held_in(params) | shift)
    end

    def rxvt_modified(params, held)
      Keys.modified(TILDE[params.to_i], held) if params.match?(/\A\d+\z/)
    end

    # The modifiers of parameters such as "1;5".
    def held_in(params) = held_keys(params[/;(\d+)/, 1].to_i)

    def tilde(params)
      found = OTHER_KEY.match(params) or return Keys.modified(TILDE[params.to_i], held_in(params))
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
      key.is_a?(Symbol) ? Keys.modified(key, held) : numbered(key, held)
    end

    def held_keys(modifiers) = [modifiers - 1, 0].max

    def numbered(code, held)
      key = CODES[code]
      return Keys.modified(key, held) if key && key != " "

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

    # The key that the byte sent for Ctrl with this character stands for.
    def control_key(code, held)
      byte = control_byte(code, held) or return
      # The byte of Escape, as for Ctrl+[, is no `control` byte.
      return held.anybits?(ALT) ? :alt_esc : :esc if byte == 0x1B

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
      key = Keys.modified(TILDE[found[1].to_i], SHIFT)
      [found[0].bytesize, key] if key
    end

    # A paste may also end in the 8-bit form that it began with. A 7-bit one may not,
    # as 0x9B is part of many UTF-8 characters.
    def start_paste
      @paste_ends = [PASTE_END.b]
      @paste_ends << "#{@introducer}201~".b if @introducer
      @searched = 0
      nil
    end

    # Like `parse`, for the text up to the end of a paste. Each byte is searched
    # about once, however many pieces the paste arrives in.
    def paste
      at, size = paste_end
      unless at
        @searched = [@buffer.bytesize - @paste_ends.map(&:bytesize).max + 1, 0].max
        return
      end

      @searched = nil
      [at + size, as_paste(@buffer.byteslice(0, at))]
    end

    # Where the first end marker is, and its size.
    def paste_end
      found = @paste_ends.filter_map do |marker|
        at = @buffer.index(marker, @searched)
        [at, marker.bytesize] if at
      end
      found.min
    end

    # Ends a paste without its end marker, of which a part may have arrived.
    def cut_paste
      text = @buffer.byteslice(0, @buffer.bytesize - partial_end.bytesize)
      @buffer = +"".b
      @searched = nil
      as_paste(text)
    end

    # As much of an end marker as the buffer ends with, maybe nothing.
    def partial_end
      starts = @paste_ends.flat_map { |marker| (1...marker.bytesize).map { |n| marker.byteslice(0, n) } }
      starts.select { |start| @buffer.end_with?(start) }.max_by(&:bytesize) || "".b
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

    def mouse_report(params, final)
      found = SGR_MOUSE.match(params)
      return unless found && final == "M"

      button, column, row = found.captures.map(&:to_i)
      action = MOUSE_BUTTONS[button & ~MOUSE_HELD]
      return unless action && [column, row].all? { |number| number.between?(1, FARTHEST_CELL) }

      Mouse.new(action, column - 1, row - 1)
    end

    # What a terminal asked to report its colour scheme says: 1 is dark, 2 light.
    def colour_scheme(params)
      found = COLOUR_SCHEME.match(params)
      Background.new(found[1] == "2") if found
    end

    # An X10 mouse report, left on by a program that crashed: three bytes follow.
    def mouse
      [6, nil] if @buffer.bytesize >= 6
    end

    def ss3
      final = @buffer.getbyte(2) or return
      modified = MODIFIED_SS3.match(@buffer)
      return modified_ss3(modified) if modified && SS3.key?(modified[2])
      return [2, :alt_O] unless final.between?(0x40, 0x7E)

      [3, ss3_key(final.chr, 0) || KEYPAD[final.chr]]
    end

    def modified_ss3(found) = [found[0].bytesize, ss3_key(found[2], held_keys(found[1].to_i))]

    def ss3_key(final, held)
      ctrl = RXVT_ARROWS.key?(final) ? CTRL : 0
      Keys.modified(SS3[final], held | ctrl)
    end

    def string_reply(pattern)
      found = pattern.match(@buffer) or return
      [found[0].bytesize, background(found[0])]
    end

    # Light is over half of the perceived luminance.
    def background(reply)
      found = BACKGROUND_REPLY.match(reply) or return
      red, green, blue = found.captures.map { |hex| hex.to_i(16).fdiv((16**hex.size) - 1) }
      Background.new((0.299 * red) + (0.587 * green) + (0.114 * blue) > 0.5)
    end

    def unfinished_reply?(pattern)
      @buffer.bytesize <= LONGEST_REPLY && pattern.match?(@buffer)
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
