# frozen_string_literal: true

require_relative "context"
require_relative "dsl"
require_relative "runtime"
require_relative "terminal"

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

      # Binds keys, or every otherwise unhandled key when none are given. With
      # `change:`, the block runs when that state changes.
      def on(*keys, change: nil, &block)
        change ||= nil # false means none too
        each_of(change) { |name| kudamono_words.watchers[state_name(name)] = block } unless change.nil?
        return kudamono_words.catch_all = block if keys.empty? && !change

        each_of(keys) { |key| kudamono_words.bindings[Context.binding_key(key)] = block }
      end

      def every(seconds, &block)
        unless seconds.respond_to?(:positive?) && seconds.positive?
          raise ArgumentError, "every needs a positive interval"
        end

        raise ArgumentError, "every needs a block" unless block

        kudamono_words.timers << Runtime::Timer.new(seconds, block)
      end

      def view(&block)
        return kudamono_words.view = block if block

        kudamono_words.view || inherited_value(:view)
      end

      def defaults = (inherited_value(:defaults) || {}).merge(kudamono_words.defaults)
      def bindings = (inherited_value(:bindings) || {}).merge(kudamono_words.bindings)
      def watchers = (inherited_value(:watchers) || {}).merge(kudamono_words.watchers)
      def timers = (inherited_value(:timers) || []) + kudamono_words.timers
      def catch_all = kudamono_words.catch_all || inherited_value(:catch_all)

      def run(**options) = new.run(**options)

      # App's own reader, whatever the app class has called its methods.
      def kudamono(name) = App.singleton_class.instance_method(name).bind_call(self)

      private

      # Arrays, ranges and other enumerables stand for what is in them, however deep.
      def each_of(keys, &block)
        case keys
        when Hash, Struct then yield keys
        when Range then each_in_range(keys, &block)
        when Enumerable
          refuse_endless(keys) if keys.respond_to?(:size) && keys.size == Float::INFINITY
          keys.each { |key| each_of(key, &block) }
        else yield keys
        end
      end

      # A range of control keys is not meant to take over Tab, Enter and Backspace.
      def each_in_range(range, &block)
        refuse_endless(range) if range.end.nil? || range.end == Float::INFINITY

        range.each { |key| each_of(key, &block) unless Context::SAME_BYTE.key?(key.to_s.to_sym) }
      end

      def refuse_endless(keys)
        raise ArgumentError, "on can't take the endless #{keys.inspect}"
      end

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

    # The size of the terminal in cells.
    def screen = kudamono.screen

    # Focuses the input or button called `name`; nil removes focus.
    def focus(name) = kudamono.focus_on(kudamono.key_for(name))

    def focused?(name) = kudamono.focus == kudamono.key_for(name)

    # Takes over the terminal until the app quits, then returns the app.
    def run(terminal: Terminal.new, clock: Runtime::MONOTONIC)
      Runtime.new(self, clock: clock).run(terminal)
      self
    end

    # For the runtime; not part of the app's vocabulary.
    def kudamono = @kudamono ||= Context.new(self.class.kudamono(:defaults))
  end

  # Defines an app class from a block of class words.
  def self.app(&block) = Class.new(App, &block)

  def self.run(&block) = app(&block).run
end
