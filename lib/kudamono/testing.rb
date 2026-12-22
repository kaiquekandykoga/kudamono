# frozen_string_literal: true

require_relative "../kudamono"

module Kudamono
  # Runs an app without a terminal, for tests.
  module Testing
    def self.start(app_class, width: 80, height: 24) = Screen.new(app_class, width, height)

    # A pretend terminal session around one app instance.
    class Screen
      def initialize(app_class, width, height)
        @now = 0.0
        @runtime = Runtime.new(app_class.new, clock: -> { @now })
        resize(width, height)
      end

      def press(*keys)
        keys.each do |key|
          @runtime.press(key)
          render
        end
        self
      end

      # Sends text the way a terminal would, one key per character.
      def type(text)
        parser = Keys.new
        press(*parser.feed(utf8(text)), *parser.flush)
      end

      # Sends text the way a terminal pastes it, which never includes the end marker.
      def paste(text)
        text = utf8(text).b
        nil while text.gsub!(Keys::PASTE_END, "")
        type("#{Keys::PASTE_START}#{text}#{Keys::PASTE_END}")
      end

      def advance(seconds)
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
        @runtime.deliver
        render
        self
      end

      def app = @runtime.app
      def to_s = @canvas.to_s
      def state = app.state
      def running? = @runtime.running?

      private

      # The parser reads UTF-8, as a terminal sends it; BINARY is raw bytes already.
      def utf8(text)
        return text if [Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY].include?(text.encoding)

        text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
      end

      def render
        @canvas = @runtime.canvas
      end
    end
  end
end
