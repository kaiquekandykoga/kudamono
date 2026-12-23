# frozen_string_literal: true

require_relative "focusable"

module Kudamono
  module Widgets
    # A label between brackets that runs its block on enter or space.
    class Button < Focusable
      def initialize(label, key:, on_press: nil, **options)
        super(key, **options)
        raise ArgumentError, "button needs a block" unless on_press

        @label = Width.clean(label).tr("\n", " ")
        @on_press = on_press
      end

      def takes?(key) = [:enter, " "].include?(key)

      def handle(key)
        return false unless takes?(key)

        @on_press.call
        true
      end

      def click(_x, _y) = handle(:enter)

      private

      def content_width(max) = [Width.of(@label) + 4, max].min
      def content_height(_width) = 1

      def draw(canvas, rect)
        super
        look = focused ? style.with(reverse: !style.reverse) : style
        canvas.write(rect.x, rect.y, face(rect.width), look)
      end

      def face(columns)
        label = Width.truncate(@label, [columns - 4, 0].max)
        room = [columns - 2 - Width.of(label), 0].max
        "[#{" " * (room / 2)}#{label}#{" " * (room - (room / 2))}]"
      end
    end
  end
end
