# frozen_string_literal: true

require_relative "../kudamono"

module Kudamono
  # Runs an app without a terminal, for tests.
  module Testing
    def self.start(app_class, width: 80, height: 24, inline: false, background: :dark)
      unless %i[light dark].include?(background)
        raise ArgumentError, "background is :light or :dark, not #{background.inspect}"
      end

      Screen.new(app_class, width, height, inline, background)
    end

    # A pretend terminal session around one app instance.
    class Screen
      def initialize(app_class, width, height, inline, background)
        @now = 0.0
        @said = []
        @runtime = Runtime.new(app_class.new, clock: -> { @now }, inline: inline, mouse: :hover)
        app.kudamono.background = background
        resize(width, height)
      end

      # Takes keys as `on` does.
      def press(*keys)
        pressed = []
        Context.each_of(keys, "press") { |key| pressed << meant(key) }
        send_keys(pressed)
      end

      # Sends text the way a terminal would, one key per character.
      def type(text)
        parser = Keys.new
        send_keys(parser.feed(utf8(text.to_s)) + parser.flush)
      end

      # Sends text the way a terminal pastes it, which never includes the end marker.
      def paste(text)
        text = utf8(text.to_s).b
        nil while text.gsub!(Keys::PASTE_END, "")
        type("#{Keys::PASTE_START}#{text}#{Keys::PASTE_END}")
      end

      def advance(seconds)
        unless seconds.is_a?(Numeric) && seconds.real? && seconds.finite?
          raise ArgumentError, "advance needs a finite number of seconds, not #{seconds.inspect}"
        end
        raise ArgumentError, "advance can't go back in time: #{seconds}" if seconds.negative?

        target = @now + seconds
        while running? && (due = @runtime.next_due) && due <= target + Runtime::EPSILON
          @now = due
          @runtime.tick
          render
        end
        @now = target
        self
      end

      def resize(width, height)
        @runtime.resize(width, height)
        render
        self
      end

      def deliver
        # Also with nothing posted, the test may have changed the state or the focus.
        @runtime.rebuild unless @runtime.deliver
        render
        self
      end

      # Clicks at a column and row, or where a text on the screen starts.
      def click(x_or_text, y = nil) = send_keys([Keys::Mouse.new(:click, *cell(x_or_text, y))])

      # Presses at `from` and moves to `to` with the button held. Each is a text on
      # the screen or [x, y]; only `to` may be off it.
      def drag(from, to)
        send_keys([Keys::Mouse.new(:click, *cell(*from))])
        send_keys([Keys::Mouse.new(:drag, *target(to))])
      end

      # Moves the pointer, without a button, to a place given as for `click`.
      def hover(x_or_text, y = nil) = send_keys([Keys::Mouse.new(:move, *cell(x_or_text, y))])

      # Turns the wheel :up or :down at a place given as for `click`.
      def scroll(x_or_text, y_or_direction, direction = nil)
        y = y_or_direction
        y, direction = nil, y_or_direction if direction.nil?
        raise ArgumentError, "can't scroll #{direction.inspect}" unless %i[up down].include?(direction)

        send_keys([Keys::Mouse.new(direction, *cell(x_or_text, y))])
      end

      # The style of the cell at a column and row, or where a text on the screen starts.
      def style_at(x_or_text, y = nil) = @canvas.style_at(*cell(x_or_text, y))

      def app = @runtime.app
      def to_s = @canvas.to_s
      def state = app.state
      def running? = @runtime.running?
      # The text the app copied last, or nil.
      def copied = app.kudamono.copied
      # The text of all that has been said so far.
      def said = @said.join("\n")

      private

      # The column and row that a test names, which has to be on the screen.
      def cell(x_or_text, y = nil)
        x, y = y.nil? && x_or_text.is_a?(String) ? place_of(x_or_text) : [x_or_text, y]
        return [x, y] if inside?(x, @canvas.width) && inside?(y, @canvas.height)

        raise ArgumentError, "no cell at #{x.inspect}, #{y.inspect} on the screen"
      end

      # A place that needn't be on the screen, unless a text names it.
      def target(to)
        return place_of(to) if to.is_a?(String)
        return to if to.is_a?(Array) && to.size == 2 && to.all?(Integer)

        raise ArgumentError, "drag needs a text or [x, y], not #{to.inspect}"
      end

      def inside?(position, size) = position.is_a?(Integer) && position >= 0 && position < size

      # The column and row where `text` first is on the screen.
      def place_of(text)
        sought = utf8(text)
        sought = sought.dup.force_encoding(Encoding::UTF_8) if sought.encoding == Encoding::BINARY
        @canvas.find(sought) or raise ArgumentError, "#{text.inspect} is not on the screen"
      end

      # A string of several characters that names no key stays as it is.
      def meant(key)
        name = Context.binding_key(key)
        return name unless key.is_a?(String) && key.length > 1
        return name if name.is_a?(String) || Keys.name?(name)

        key
      end

      def send_keys(keys)
        keys.each do |key|
          @runtime.press(key)
          render
        end
        self
      end

      # The parser reads UTF-8, as a terminal sends it; BINARY is raw bytes already.
      def utf8(text)
        return text if [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].include?(text.encoding)

        text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
      end

      def render
        @runtime.take_said.each { |canvas| @said.concat(canvas.text_rows) }
        @canvas = @runtime.canvas
      end
    end
  end
end
