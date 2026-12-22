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

  test "a state may take the name of a method State uses itself" do
    names = %i[raise check! define_singleton_method extend]
    state = Kudamono::State.new(names.to_h { [_1, _1.to_s] })
    names.each { |name| assert_equal name.to_s, state[name] }
    state[:raise] = "set"
    assert_equal "set", state.public_send(:raise)
    error = assert_raise(NoMethodError) { state[:typo] }
    assert_equal "undeclared state :typo", error.message
    assert_raise(NoMethodError) { state[:typo] = 1 }
    assert_raise(NoMethodError) { state.typo }
  end

  test "data defaults are copied, members included, without calling the app's initialize" do
    point = Data.define(:tags, :count) do
      def initialize(tags:, count:)
        @seen = count
        super(tags: tags, count: count + 1)
      end
      attr_reader :seen
    end
    default = point.new(tags: [], count: 0)
    state = Kudamono::State.new(point: default)
    state.point.tags << 1
    assert_equal [[], [1]], [default.tags, state.point.tags]
    assert_equal [1, 0], [state.point.count, state.point.seen]
    assert_true state.point.frozen?
  end

  test "data that contains itself is copied with its cycle" do
    node = Data.define(:kids).new(kids: [])
    node.kids << node
    state = Kudamono::State.new(node: node)
    assert_same state.node, state.node.kids[0]
    assert_not_same node, state.node
  end

  test "array subclass defaults keep their class and are copied unfrozen" do
    list = Class.new(Array)
    default = list[[+"a"]].freeze
    state = Kudamono::State.new(items: default)
    assert_instance_of list, state.items
    state.items[0] << "!"
    state.items << 2
    assert_equal [["a", "!"], 2], state.items
    assert_equal [["a"]], default
  end

  test "the elements of a set default are copied, unless it compares by identity" do
    item = [2]
    defaults = { picked: Set[[1]], same: Set.new.compare_by_identity << item }
    state = Kudamono::State.new(defaults)
    state.picked.first << 3
    assert_equal Set[[1]].to_a, defaults[:picked].to_a
    assert_same item, state.same.first
    assert_true state.same.include?(item)
  end

  test "the keys of a hash default are copied, unless it compares by identity" do
    item = [2]
    table = Class.new(Hash)
    defaults = { map: table[[1], :a], same: {}.compare_by_identity.tap { _1[item] = 1 } }
    state = Kudamono::State.new(defaults)
    assert_instance_of table, state.map
    state.map.keys.first << 3
    assert_equal [[1]], defaults[:map].keys
    assert_same item, state.same.keys.first
  end

  test "the default value of a hash default is copied, and a default proc stays" do
    defaults = { tags: Hash.new([]), auto: Hash.new { |_, name| name.to_s } }
    state = Kudamono::State.new(defaults)
    state.tags[:x] << 1
    assert_equal [], defaults[:tags][:x]
    assert_equal [[1], "y"], [state.tags[:y], state.auto[:y]]
  end


  test "a struct member may be named like a method" do
    team = Struct.new(:members, :dup, :each)
    defaults = { team: team.new(["Ada"], [1], []) }
    state = Kudamono::State.new(defaults)
    state.team[:members] << "Bo"
    state.team[:dup] << 2
    assert_equal [["Ada"], [1]], [defaults[:team][:members], defaults[:team][:dup]]
    assert_equal [%w[Ada Bo], [1, 2]], [state.team[:members], state.team[:dup]]
  end

  test "a data member may be named like a method" do
    student = Data.define(:name, :class, :instance_variables, :instance_variable_get, :instance_variable_set)
    defaults = { student: student.new(+"Ada", [1], 2, 3, 4) }
    state = Kudamono::State.new(defaults)
    state.student.name << "!"
    state.student.class << 2
    assert_equal ["Ada", [1]], [defaults[:student].name, defaults[:student].class]
    assert_equal ["Ada!", [1, 2], 2], [state.student.name, state.student.class, state.student.instance_variables]
  end


  test "a name that can be no symbol is an unknown one" do
    state = Kudamono::State.new(count: 1)
    [nil, 1].each do |name|
      assert_raise_message("undeclared state #{name.inspect}") { state[name] }
      assert_raise_message("undeclared state #{name.inspect}") { state[name] = 2 }
      assert_raise(NoMethodError) { state[name] }
    end
  end
end
