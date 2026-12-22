# frozen_string_literal: true

require "test_helper"

class StateTest < Test::Unit::TestCase
  test "declared names have accessors and brackets" do
    state = Kudamono::State.new(count: 1, name: "a")
    state.count += 1
    state[:name] = "b"
    assert_equal [2, "b"], [state[:count], state.name]
  end

  test "unknown names raise NoMethodError" do
    state = Kudamono::State.new(count: 1)
    assert_raise(NoMethodError) { state.nope }
    assert_raise(NoMethodError) { state.nope = 1 }
    assert_raise(NoMethodError) { state[:nope] }
    assert_raise(NoMethodError) { state[:nope] = 1 }
  end

  test "defaults are copied deeply" do
    defaults = { items: [["a"]], map: { key: +"v" } }
    state = Kudamono::State.new(defaults)
    state.items[0][0] << "!"
    state.map[:key] << "!"
    state.items << 2
    assert_equal({ items: [["a"]], map: { key: "v" } }, defaults)
  end

  test "set defaults are copied" do
    defaults = { picked: Set[1], nested: [Set[2]] }
    state = Kudamono::State.new(defaults)
    state.picked << 3
    state.nested[0] << 4
    assert_equal({ picked: Set[1], nested: [Set[2]] }, defaults)
  end
end
