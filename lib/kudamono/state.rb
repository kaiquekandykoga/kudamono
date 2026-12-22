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
        when Hash then copy_pairs(value, copies)
        when Struct then copy_members(value, copies)
        when Data then copy_data(value, copies)
        when Set then copy_elements(value, copies)
        when String then value.dup
        else value
        end
      end
    end

    # Each copy goes into `copies` before its contents, which may lead back to it.
    def self.copy_items(array, copies)
      result = copies[array] = array.dup
      result.map! { |item| copy(item, copies) }
    end

    # Stored afresh, so that each key is found by what it holds now. String keys
    # are frozen, so they can stay.
    def self.copy_pairs(hash, copies)
      result = copies[hash] = hash.dup
      # Setting a default would drop the proc.
      result.default = copy(hash.default, copies) unless hash.default_proc
      return result.transform_values! { |item| copy(item, copies) } if hash.compare_by_identity?

      result.clear
      hash.each_pair do |key, item|
        result.store(key.is_a?(String) ? key : copy(key, copies), copy(item, copies))
      end
      result
    end

    # A member may be named like any method, so Struct's and Kernel's own are called.
    def self.copy_members(struct, copies)
      result = copies[struct] = Kernel.instance_method(:dup).bind_call(struct)
      Struct.instance_method(:members).bind_call(result).each do |name|
        value = Struct.instance_method(:[]).bind_call(result, name)
        Struct.instance_method(:[]=).bind_call(result, name, copy(value, copies))
      end
      result
    end

    # Added afresh, so that each element is found by what it holds now.
    def self.copy_elements(set, copies)
      result = copies[set] = set.dup
      return result if set.compare_by_identity?

      result.clear
      set.each { |item| result << copy(item, copies) }
      result
    end

    # A Data's members can't be set later, and the app's own initialize may convert
    # its arguments, so Data's is called on a blank one.
    def self.copy_data(data, copies)
      result = copies[data] = Kernel.instance_method(:class).bind_call(data).allocate
      copy_variables(data, result)
      members = Data.instance_method(:to_h).bind_call(data).transform_values { |item| copy(item, copies) }
      Data.instance_method(:initialize).bind_call(result, **members)
      result
    end
    def self.copy_variables(from, to)
      Kernel.instance_method(:instance_variables).bind_call(from).each do |name|
        value = Kernel.instance_method(:instance_variable_get).bind_call(from, name)
        Kernel.instance_method(:instance_variable_set).bind_call(to, name, value)
      end
    end
    private_class_method :copy_items, :copy_pairs, :copy_members, :copy_elements, :copy_data, :copy_variables

    def self.undeclared(name)
      raise NoMethodError.new("undeclared state #{name.inspect}", symbol(name))
    end

    # What can be no symbol is left as it is, and so is no state.
    def self.symbol(name) = name.respond_to?(:to_sym) ? name.to_sym : name

    # A state may take any name, even that of a method, so nothing here sends
    # self one once the accessors are in.
    def initialize(defaults)
      values = @values = defaults.to_h { |name, value| [name.to_sym, State.copy(value)] }
      extend(Module.new do
        values.each_key do |name|
          define_method(name) { @values[name] }
          define_method(:"#{name}=") { |value| @values[name] = value }
        end
      end)
    end

    def [](name) = @values.fetch(State.symbol(name)) { State.undeclared(name) }

    def []=(name, value)
      key = State.symbol(name)
      State.undeclared(name) unless @values.key?(key)
      @values[key] = value
    end
  end
end
