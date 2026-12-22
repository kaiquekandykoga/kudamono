# frozen_string_literal: true

module Kudamono
  # The words available inside `view`. Each one adds a widget to the current container.
  module DSL
    def label(content, **options) = kudamono.add(Widgets::Label.new(content, **options))

    def vertical(**options, &block) = kudamono.nest(Widgets::Vertical.new(**options), &block)

    def horizontal(**options, &block) = kudamono.nest(Widgets::Horizontal.new(**options), &block)

    def grid(**options, &block) = kudamono.nest(Widgets::Grid.new(**options), &block)

    def overlay(**options, &block) = kudamono.nest(Widgets::Overlay.new(**options), &block)

    # The block runs on Enter or Space. Without a name the button is told apart by
    # where its block is written and how many came from there before it.
    def button(label, name: nil, **options, &block)
      key = name ? name.to_sym : kudamono.anonymous_key(block&.source_location)
      on_press = block && -> { kudamono.run_block(self, block) }
      kudamono.add(Widgets::Button.new(label, key: key, on_press: on_press, **options))
    end

    # The block runs on Enter with the value.
    def input(key, **options, &block)
      kudamono.add(Widgets::Input.new(key, **kudamono.binding_for(self, key, block), **options))
    end
  end
end
