# frozen_string_literal: true

module Kudamono
  # The words available inside `view`. Each one adds a widget to the current container.
  module DSL
    def text(content, **options) = kudamono.add(Widgets::Text.new(content, **options))

    def column(**options, &block) = kudamono.nest(Widgets::Column.new(**options), &block)

    def row(**options, &block) = kudamono.nest(Widgets::Row.new(**options), &block)

    def box(**options, &block) = kudamono.nest(Widgets::Box.new(**options), &block)

    def spacer(**options) = kudamono.add(Widgets::Spacer.new(**options))

    def progress(value, **options) = kudamono.add(Widgets::Progress.new(value, **options))

    def table(rows, **options) = kudamono.add(Widgets::Table.new(rows, **options))

    # The block runs on Enter with the selected item and its index.
    def list(key, items, **options, &block)
      kudamono.add(Widgets::List.new(key, items, **kudamono.binding_for(self, :list, key, block), **options))
    end

    # The block runs on Enter with the value.
    def input(key, **options, &block)
      kudamono.add(Widgets::Input.new(key, **kudamono.binding_for(self, :input, key, block), **options))
    end
  end
end
