# frozen_string_literal: true

require_relative "focusable"

module Kudamono
  module Widgets
    # Selectable rows; the selected index lives in state.
    class List < Focusable
      def initialize(key, items, **options)
        super(key, **options)
        @items = items.to_a
        @labels = @items.map { |item| Width.clean(item).tr("\n", " ") }
        @state[@key] = index unless @items.empty?
      end

      def handle(key)
        case key
        when :up then move(-1)
        when :down then move(1)
        when :home then move(-@items.size)
        when :end then move(@items.size)
        when :page_up then move(-page)
        when :page_down then move(page)
        when :enter then choose
        else false
        end
      end

      private

      def index = @state[@key].to_i.clamp(0, [@items.size - 1, 0].max)

      def page = @memory.fetch(:page, 1)

      def move(delta)
        @state[@key] = (index + delta).clamp(0, [@items.size - 1, 0].max) unless @items.empty?
        true
      end

      def choose
        return false unless @on_enter

        @on_enter.call(@items[index], index) unless @items.empty?
        true
      end

      def content_width(max) = [@labels.map { |label| Width.of(label) }.max || 0, max].min
      def content_height(_width) = @items.size

      def draw(canvas, rect)
        super
        @memory[:page] = rect.height
        top = [index - rect.height + 1, 0].max
        @labels.drop(top).first(rect.height).each_with_index do |label, row|
          draw_row(canvas, rect, row, label, selected: top + row == index)
        end
      end

      def draw_row(canvas, rect, row, label, selected:)
        label = Width.truncate(label, rect.width)
        look = style
        if selected
          label += " " * (rect.width - Width.of(label))
          look = style.merge(focused ? { reverse: true } : { bold: true })
        end
        canvas.write(rect.x, rect.y + row, label, look)
      end
    end
  end
end
