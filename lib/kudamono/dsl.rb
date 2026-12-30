# frozen_string_literal: true

module Kudamono
  # The words available inside `view`. Each one adds a widget to the current container.
  #
  # Every layout takes `name:`, which makes it focusable, and `keys:`, a hash from keys
  # to blocks that work while the focus is on it or inside it.
  module DSL
    def label(content, **options)
      # Asked for once, as a view can have hundreds of labels.
      context = kudamono
      context.add(Widgets::Label.new(context.themed_spans(content), **context.themed(options)))
    end

    # With `count:`, the block is called with an index, once for each child that can
    # be in sight, and adds that one child. With `scroll:`, true or :end, the user
    # scrolls it, and it needs a name. A list that scrolls, or that has `scroll_to:`,
    # takes `scrollbar:`.
    def vertical(count: nil, name: nil, keys: nil, scroll: nil, **options, &block)
      options = kudamono.themed(options)
      list = scroll ? Widgets::ScrollingVertical.new(scroll: scroll, **options) : Widgets::Vertical.new(**options)
      raise ArgumentError, "scroll needs a name" if scroll && !name

      return kudamono.nest(self, list, name: name, keys: keys, &block) if count.nil?

      kudamono.repeat(self, list, count, name: name, keys: keys, &block)
    end

    # With `scroll:` true, the user scrolls it sideways, and it needs a name.
    def horizontal(name: nil, keys: nil, scroll: nil, **options, &block)
      raise ArgumentError, "invalid scroll #{scroll.inspect}" unless [true, false, nil].include?(scroll)
      raise ArgumentError, "scroll needs a name" if scroll && !name

      layout = scroll ? Widgets::ScrollingHorizontal : Widgets::Horizontal
      kudamono.nest(self, layout.new(**kudamono.themed(options)), name: name, keys: keys, &block)
    end

    def grid(name: nil, keys: nil, **options, &block)
      kudamono.nest(self, Widgets::Grid.new(**kudamono.themed(options)), name: name, keys: keys, &block)
    end

    def overlay(name: nil, keys: nil, **options, &block)
      kudamono.nest(self, Widgets::Overlay.new(**kudamono.themed(options)), name: name, keys: keys, &block)
    end

    # Cells of the app's own: the block writes them on the area it is given, when the
    # widget is painted.
    def draw(**options, &block)
      Widgets::Node.refuse(options.keys & %i[theme])
      on_draw = block && ->(area) { kudamono.run_draw(self, block, area) }
      kudamono.add(Widgets::Drawing.new(on_draw, theme: kudamono.theme, **kudamono.themed(options)))
    end

    # The block runs on Enter or Space. Without a name the button is told apart by
    # where its block is written, the line that calls `button` (symbol blocks are
    # written nowhere) and how many came from there before it.
    def button(label, name: nil, **options, &block)
      Widgets::Node.refuse(options.keys & %i[key on_press])
      from = caller_locations(1, 1).first
      site = [block&.source_location, from.path, from.lineno]
      key = name ? kudamono.key_for(name) : kudamono.anonymous_key(site)
      on_press = block && -> { kudamono.run_block(self, block) }
      kudamono.add(Widgets::Button.new(label, key: key, on_press: on_press, **kudamono.themed(options)))
    end

    # The block runs on Enter with the value. A multiline one takes several lines.
    # With `in:` it edits that field of another object than the state. `name:` is
    # what `focus` calls it.
    def input(key, multiline: false, **options, &block)
      Widgets::Node.refuse(options.keys & %i[state field memory on_enter copy kill])
      widget = multiline ? Widgets::MultilineInput : Widgets::Input
      # `in` is a keyword, so it can't be a parameter; nor is `in: nil` the same as none.
      binding = kudamono.binding_for(self, key, block, options.slice(:in, :name))
      kudamono.add(widget.new(binding.delete(:key), **binding, **kudamono.themed(options.except(:in, :name))))
    end
  end
end
