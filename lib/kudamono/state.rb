# frozen_string_literal: true

module Kudamono
  # App data with one accessor per declared name, so typos raise.
  class State
    # A copy that changing the value in place leaves alone. `copies` maps each
    # container already copied to its copy, so that cycles stay cycles.
    def self.copy(value, copies = {}.compare_by_identity)
      copies.fetch(value) do
        case value
        when Array then copy_items(value, copies)
        when Hash then copy_values(value, copies)
        when Struct then copy_members(value, copies)
        when String, Set then value.dup
        else value
        end
      end
    end

    # Each copy goes into `copies` before its contents, which may lead back to it.
    def self.copy_items(array, copies)
      result = copies[array] = []
      array.each { |item| result << copy(item, copies) }
      result
    end

    def self.copy_values(hash, copies)
      result = copies[hash] = hash.dup
      result.transform_values! { |item| copy(item, copies) }
    end

    def self.copy_members(struct, copies)
      result = copies[struct] = struct.dup
      result.members.each { |name| result[name] = copy(result[name], copies) }
      result
    end
    private_class_method :copy_items, :copy_values, :copy_members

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
