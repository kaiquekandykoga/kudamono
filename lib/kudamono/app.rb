# frozen_string_literal: true

require_relative "context"
require_relative "dsl"
require_relative "runtime"
require_relative "terminal"
require_relative "theme"

module Kudamono
  # Base class of applications. The class words declare the app; its instance
  # is where view, key and timer blocks run.
  class App
    include DSL

    # No constants here: they would hide the app's own of the same name.

    class << self
      # Builds the context before any other thread can hold the app.
      def new(...) = super.tap(&:kudamono)

      def title(text = nil)
        return kudamono_words.title = text if text

        kudamono_words.title || inherited_value(:title)
      end

      def state(**defaults)
        kudamono_words.defaults.merge!(defaults.transform_keys(&:to_sym))
      end

      # Names colours for fg: and bg:, on both backgrounds or on :light or :dark.
      def theme(background = nil, **colours)
        own = kudamono_words.themes
        own[background] = own.fetch(background, {}).merge(Theme.declaration(background, colours))
      end

      # Binds keys, or every otherwise unhandled key when none are given. With
      # `change:`, the block runs when that state changes. `help:` describes the keys.
      def on(*keys, change: nil, help: nil, &block)
        change ||= nil # false means none too
        help ||= nil
        unless help.nil? || (block && !change && !keys.empty?)
          raise ArgumentError, "on(help:) needs keys and a block, and no change:"
        end

        Context.each_of(change, "on") { |name| kudamono_words.watchers[state_name(name)] = block } unless change.nil?
        # false, unlike nil, drops the inherited one.
        return kudamono_words.catch_all = block || false if keys.empty? && !change

        bound = []
        Context.each_of(keys, "on") { |key| bound << Context.binding_key(key) }
        bound.each { |key| kudamono_words.bindings[key] = block }
        Help.describe(kudamono_words.helps, bound, help)
      end

      # With `if:`, a block or the name of a state or method, the timer runs only
      # while that holds.
      def every(seconds, if: nil, &block)
        condition = binding.local_variable_get(:if)
        unless seconds.respond_to?(:positive?) && seconds.positive?
          raise ArgumentError, "every needs a positive interval"
        end

        raise ArgumentError, "every needs a block" unless block

        unless condition.nil? || condition.is_a?(Symbol) || condition.is_a?(Proc)
          raise ArgumentError, "every takes a block or a symbol as if:, not #{condition.inspect}"
        end

        kudamono_words.timers << Runtime::Timer.new(seconds, block, condition)
      end

      def view(&block)
        return kudamono_words.view = block if block

        kudamono_words.view || inherited_value(:view)
      end

      def defaults = (inherited_value(:defaults) || {}).merge(kudamono_words.defaults)
      def bindings = (inherited_value(:bindings) || {}).merge(kudamono_words.bindings)
      # A binding of the class's own replaces the description it inherits too.
      def helps
        inherited = (inherited_value(:helps) || {}).reject { |key, _| kudamono_words.bindings.key?(key) }
        inherited.merge(kudamono_words.helps)
      end

      def watchers = (inherited_value(:watchers) || {}).merge(kudamono_words.watchers)
      def timers = (inherited_value(:timers) || []) + kudamono_words.timers
      def themes
        (inherited_value(:themes) || {}).merge(kudamono_words.themes) { |_, old, new| old.merge(new) }
      end

      def catch_all
        own = kudamono_words.catch_all
        own.nil? ? inherited_value(:catch_all) : own || nil
      end

      def run(**options) = new.run(**options)

      # App's own reader, whatever the app class has called its methods.
      def kudamono(name) = App.singleton_class.instance_method(name).bind_call(self)

      private

      def state_name(name)
        return name.to_sym if name.respond_to?(:to_sym)

        raise ArgumentError, "on(change:) takes the names of states, not #{name.inspect}"
      end

      def inherited_value(name) = (superclass.kudamono(name) unless self == App)

      def kudamono_words = @kudamono_words ||= Context::Words.blank
    end

    def state = kudamono.state

    def quit
      kudamono.quit = true
    end

    # Paints every cell next time, for when something else wrote on the screen.
    def redraw
      kudamono.redraw = true
      nil
    end

    # Runs the block later on the app's own thread, then draws again.
    def post(&block)
      raise ArgumentError, "post needs a block" unless block

      kudamono.post(block)
    end

    # Prints above an inline app, for good. Takes what `label` does, or with a block
    # any view words.
    def say(*content, **options, &block)
      unless block ? content.empty? && options.empty? : content.size == 1
        raise ArgumentError, "say takes either a text, with the options of label, or a block"
      end

      kudamono.say do
        next kudamono.run_block(self, block) if block

        DSL.instance_method(:label).bind_call(self, content.first, **options)
      end
    end

    # Runs the block once on the app's own thread, that many seconds from now, then
    # draws again. `cancel` on what it returns drops it.
    def after(seconds, &block) = kudamono.after(seconds, block)

    # Gives the terminal back while the block runs, for another program to use, and
    # returns what the block does.
    def suspend(&block)
      raise ArgumentError, "suspend needs a block" unless block

      kudamono.suspend(self, &block)
    end

    # Puts the text on the clipboard, if the terminal lets programs do that.
    def copy(text)
      kudamono.copy(text)
      nil
    end

    # Tells the user, such as in another window, with a notification or else the bell.
    def notify(text)
      kudamono.notify(text)
      nil
    end

    # Shows how far some work is, a number from 0 to 1, or true when that isn't known,
    # where the terminal can, such as on its tab. nil shows none.
    def progress(value)
      kudamono.progress = value
      nil
    end

    # What the keys do now, as pairs of keys and a text, for those described.
    def help = kudamono.help

    # The size of the terminal in cells.
    def screen = kudamono.screen

    # Focuses the input or button called `name`; nil removes focus.
    def focus(name) = kudamono.seek(kudamono.key_for(name))

    def focused?(name) = kudamono.focus == kudamono.key_for(name)

    # Whether the mouse pointer is over the layout, button or input called `name`, or
    # something inside it; with `index`, over that child of the layout. nil asks
    # whether it is over nothing named.
    def hovered?(name, index = nil) = kudamono.hovered?(name, index)

    # Scrolls the `vertical` with `scroll:` called `name` by :up, :down, :page_up,
    # :page_down, :home, :end or a number of rows, negative ones going up; or the
    # `horizontal` by :left, :right, :home, :end or a number of columns.
    def scroll(name, by)
      kudamono.scroll(name, by)
      nil
    end

    # Takes over the terminal until the app quits, then returns the app. With
    # `inline:` it draws below the prompt, as high as the view needs. With `mouse:`
    # the terminal reports clicks and drags, and with `mouse: :hover` every move of
    # the pointer too, except to an inline app.
    def run(terminal: Terminal.new, clock: Runtime::MONOTONIC, inline: false, mouse: false)
      Runtime.new(self, clock: clock, inline: inline, mouse: mouse).run(terminal)
      self
    end

    # For the runtime; not part of the app's vocabulary.
    def kudamono = @kudamono ||= Context.new(self.class.kudamono(:defaults), self.class.kudamono(:themes))
  end

  # Defines an app class from a block of class words.
  def self.app(&block) = Class.new(App, &block)

  def self.run(**options, &block) = app(&block).run(**options)
end
