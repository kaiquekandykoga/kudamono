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

  test "struct defaults are copied, members included" do
    plain = Struct.new(:tags)
    keyworded = Struct.new(:tags, keyword_init: true)
    defaults = { a: plain.new([]), b: keyworded.new(tags: []), c: [plain.new([+"x"]).freeze] }
    state = Kudamono::State.new(defaults)
    state.a.tags << 1
    state.b.tags << 2
    state.c[0].tags[0] << "!"
    assert_equal [[], [], ["x"]], [defaults[:a].tags, defaults[:b].tags, defaults[:c][0].tags]
    assert_equal [[1], [2], ["x!"]], [state.a.tags, state.b.tags, state.c[0].tags]
  end

  test "values that contain themselves are copied with their cycles" do
    list = []
    list << list
    tree = { kids: [] }
    tree[:kids] << { parent: tree }
    node = Struct.new(:link).new
    node.link = [node]
    state = Kudamono::State.new(list: list, tree: tree, node: node)
    assert_same state.list, state.list[0]
    assert_same state.tree, state.tree[:kids][0][:parent]
    assert_same state.node, state.node.link[0]
    assert_not_same tree, state.tree
    assert_not_same node, state.node
  end

  test "copied hashes keep their default procs and compare by identity" do
    key = +"k"
    defaults = { auto: Hash.new { |hash, name| hash[name] = [] }, same: {}.compare_by_identity.tap { _1[key] = 1 } }
    state = Kudamono::State.new(defaults)
    assert_equal [], state.auto[:x]
    assert_equal [true, 1], [state.same.compare_by_identity?, state.same[key]]
  end
end
