# frozen_string_literal: true

module Kudamono
  # Stands in for the state in an input bound with `in:`: whatever key it is asked
  # for, it reads and writes one field of the app's own object.
  class Field
    # Tells inputs apart by the record, wherever it has moved to. Never equal to a name.
    Identity = Data.define(:object, :name)

    def initialize(target, name)
      @target = target
      @name = case target
              when Hash then name
              when Array then index(name)
              else accessor(name)
              end
    end

    # Through BasicObject, as the object may have its own `__id__`.
    def identity = Identity.new(BasicObject.instance_method(:__id__).bind_call(@target), @name)

    def [](_key = nil)
      case @target
      when Hash then @target.fetch(@name, nil)
      when Array then @target[@name]
      else call(@name)
      end
    end

    def []=(_key, value)
      case @target
      when Hash, Array then @target[@name] = value
      else call(:"#{@name}=", value)
      end
    end

    private

    def index(name)
      return name if name.is_a?(Integer) && name >= 0 && name < @target.size

      raise ArgumentError, "input #{name.inspect} needs an index inside the array of #{@target.size}"
    end

    def accessor(name)
      return name.to_sym if name.respond_to?(:to_sym) && public?(name.to_sym) && public?(:"#{name}=")

      raise ArgumentError,
            "input #{name.inspect} needs an object with #{label(name)} and #{label(name)}=, not #{described}"
    end

    def label(name) = name.respond_to?(:to_sym) ? name.to_sym : name.inspect

    # Kernel's own, as a record may have a field of any name.
    def public?(method) = Kernel.instance_method(:respond_to?).bind_call(@target, method)

    def call(...) = Kernel.instance_method(:public_send).bind_call(@target, ...)

    def described
      nil.equal?(@target) ? "nil" : "an instance of #{Kernel.instance_method(:class).bind_call(@target)}"
    end
  end
end
