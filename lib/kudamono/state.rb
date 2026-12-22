# frozen_string_literal: true

module Kudamono
  # App data with one accessor per declared name, so typos raise.
  class State
    # A copy that changing the value in place leaves alone.
    def self.copy(value)
      case value
      when Array then value.map { |item| copy(item) }
      when Hash then value.dup.transform_values! { |item| copy(item) }
      when String, Set then value.dup
      else value
      end
    end

    def initialize(defaults)
      @values = defaults.to_h { |name, value| [name.to_sym, State.copy(value)] }
      @values.each_key do |name|
        define_singleton_method(name) { @values[name] }
        define_singleton_method(:"#{name}=") { |value| @values[name] = value }
      end
    end

    def [](name)
      check!(name)
      @values[name.to_sym]
    end

    def []=(name, value)
      check!(name)
      @values[name.to_sym] = value
    end

    private

    def check!(name)
      return if @values.key?(name.to_sym)

      raise NoMethodError.new("undeclared state #{name.inspect}", name.to_sym)
    end
  end
end
