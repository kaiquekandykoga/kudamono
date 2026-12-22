# frozen_string_literal: true

require "app_helper"

class WatcherTest < AppTestCase
  test "a change calls the block on the app, with the new value and the previous one, before painting" do
    screen = start do
      state query: "a", seen: []
      def note(*values) = state.seen << values
      on(change: :query) { |query, before| note(query, before) }
      on("x") { state.query = "b" }
      view { label state.seen.join(",") }
    end
    assert_empty screen.state.seen
    screen.press("x")
    assert_equal [["b", "a"]], screen.state.seen
    assert_equal "b,a", screen.to_s.rstrip
  end

  test "in place changes count, however deep" do
    screen = start do
      state items: [], data: { "a" => ["x"] }, name: +"a", seen: []
      on(change: %i[items data name]) { |value, before| state.seen << [before, Kudamono::State.copy(value)] }
      on("a") { state.items << "i" }
      on("b") { state.data["a"].first << "y" }
      on("c") { state.name << "z" }
      view { label "" }
    end
    screen.press("a", "b", "c")
    assert_equal [[[], ["i"]], [{ "a" => ["x"] }, { "a" => ["xy"] }], %w[a az]], screen.state.seen
  end

  test "an equal value is not a change, and neither is a NaN that stays" do
    screen = start do
      state count: 1, text: "a", ratio: Float::NAN, ratios: [Float::NAN], calls: 0
      on(change: %i[count text ratio ratios]) { state.calls += 1 }
      on("x") do
        state.count = 1
        state.text = "a".dup
      end
      view { label "" }
    end
    screen.press("x", "y")
    assert_equal 0, screen.state.calls
  end

  test "defaults and what initialize sets are not changes" do
    app = Kudamono.app do
      state count: 0, calls: 0
      def initialize
        super
        state.count = 5
      end
      on(change: :count) { state.calls += 1 }
      view { label "" }
    end
    screen = start(app)
    screen.press("x")
    assert_equal 0, screen.state.calls
  end

  test "several changes in one event are one call, and a paste is one event" do
    screen = start do
      state draft: "", log: []
      on(change: "draft") { |value, before| state.log << [before, value] }
      on(:f1) { 3.times { state.draft += "!" } }
      view { input :draft }
    end
    screen.type("ab")
    screen.paste("cd")
    screen.press(:f1)
    assert_equal [["", "a"], %w[a ab], %w[ab abcd], %w[abcd abcd!!!]], screen.state.log
  end

  test "the previous value stays as it was even if the block changes the new one" do
    screen = start do
      state items: [], log: []
      on(change: :items) do |items, before|
        state.log << before.size
        items << :more if items.size < 3
      end
      on("x") { state.items << :x }
      view { label "" }
    end
    screen.press("x")
    assert_equal [0, 1, 2], screen.state.log
  end

  test "timers and posts trigger callbacks" do
    screen = start do
      state count: 0, log: []
      every(1) { state.count += 1 }
      on(change: :count) { |count| state.log << count }
      view { label "" }
    end
    screen.advance(1)
    screen.app.post { state.count += 10 }
    screen.app.post { state.count += 10 }
    screen.deliver
    assert_equal [1, 21], screen.state.log
  end

  test "callbacks run in the order declared, and again for what they changed" do
    screen = start do
      state a: 0, b: 0, log: []
      on(change: :b) { |b| state.log << [:b, b] }
      on(change: :a) do |a|
        state.log << [:a, a]
        state.b = a * 2
      end
      on("x") { state.a += 1 }
      view { label "#{state.a} #{state.b}" }
    end
    screen.press("x")
    assert_equal [[:a, 1], [:b, 2]], screen.state.log
    assert_equal "1 2", screen.to_s.rstrip
  end

  test "a callback may take 100 rounds to settle, but no more" do
    app = Kudamono.app do
      state count: 0, limit: 0
      on(change: :count) { state.count += 1 if state.count < state.limit }
      on("x") { state.count = 1 }
      view { label "" }
    end
    screen = start(app)
    screen.state.limit = 100
    screen.press("x")
    assert_equal 100, screen.state.count

    screen = start(app)
    screen.state.limit = 101
    assert_raise_message("on(change: :count) keeps changing state") { screen.press("x") }
  end

  test "nothing runs after quit" do
    app = Kudamono.app do
      state a: 0, b: 0, log: []
      on(change: :a) do |a|
        state.log << :a
        quit if a == 2
      end
      on(change: :b) { state.log << :b }
      on("q") do
        state.a = 1
        quit
      end
      on("c") { state.a, state.b = 2, 2 }
      view { label "" }
    end
    screen = start(app)
    screen.press("q")
    assert_empty screen.state.log
    screen = start(app)
    screen.press("c")
    assert_equal [:a], screen.state.log
    assert_false screen.running?
  end

  test "an undeclared name raises at start" do
    error = assert_raise(NoMethodError) do
      start do
        on(change: :nope) { nil }
        view { label "" }
      end
    end
    assert_include error.message, "undeclared state :nope"
  end

  test "an error in a callback propagates" do
    screen = start do
      state a: 0
      on(change: :a) { raise "boom" }
      on("x") { state.a = 1 }
      view { label "" }
    end
    assert_raise_message("boom") { screen.press("x") }
  end

  test "subclasses inherit callbacks and replace them by name without changing the parent" do
    parent = Kudamono.app do
      state a: 0, b: 0, log: []
      on(change: %i[a b]) { state.log << :parent }
      on("x") do
        state.a += 1
        state.b += 1
      end
      view { label "" }
    end
    child = Class.new(parent) { on(change: :b) { state.log << :child } }
    assert_equal %i[parent child], start(child).press("x").state.log
    assert_equal %i[parent parent], start(parent).press("x").state.log
  end

  test "change: never sets the catch-all, and keys given with it are bound too" do
    screen = start do
      state a: 0, log: []
      on { |key| state.log << [:any, key] }
      on(change: :a) { |*args| state.log << args }
      on(change: []) { state.log << :none }
      on("r", change: :a) { |value, *| state.log << [:both, value] }
      on("x") { state.a = 1 }
      view { label "" }
    end
    screen.press("z", "r", "x")
    assert_equal [[:any, "z"], [:both, "r"], [:both, 1]], screen.state.log
  end

  test "state may be called copy or snapshot" do
    screen = start do
      state copy: [], snapshot: 0, log: []
      on(change: %i[copy snapshot]) { |value| state.log << value.dup }
      on("x") do
        state.copy << 1
        state.snapshot = 2
      end
      view { label "" }
    end
    assert_equal [[1], 2], screen.press("x").state.log
  end

  test "change: without a block does nothing, like a key without one" do
    screen = start do
      state a: 0
      on(change: :a)
      on("x") { state.a = 1 }
      view { label state.a }
    end
    assert_equal "1", screen.press("x").to_s.rstrip
  end

  test "in place changes to a set count" do
    screen = start do
      state picked: Set.new, seen: []
      on(change: :picked) { |value, before| state.seen << [before, value.dup] }
      on("a") { state.picked << 1 }
      view { label "" }
    end
    screen.press("a")
    assert_equal [[Set[], Set[1]]], screen.state.seen
  end

  test "the view does not run again once a callback has quit" do
    builds = 0
    screen = start do
      state a: 0
      on("a") { state.a = 1 }
      on(change: :a) { quit }
      view { label builds += 1 }
    end
    screen.press("a")
    assert_equal 1, builds
  end

  test "an app that quit before the first build still builds once" do
    app = Kudamono.app do
      def initialize
        super
        quit
      end
      view { label "x" }
    end
    assert_equal "x", start(app).to_s.strip
  end

  test "in place changes to a struct count" do
    point = Struct.new(:tags)
    screen = start do
      state box: point.new([]), seen: []
      on(change: :box) { |value, before| state.seen << [before.tags.dup, value.tags.dup] }
      on("a") { state.box.tags << 1 }
      view { label "" }
    end
    screen.press("a")
    assert_equal [[[], [1]]], screen.state.seen
  end

  test "state that contains itself can be watched" do
    screen = start do
      tree = { kids: [] }
      tree[:kids] << { parent: tree }
      state tree: tree, calls: 0
      on(change: :tree) { state.calls += 1 }
      on("a") { state.tree[:kids] << { parent: state.tree } }
      view { label "" }
    end
    screen.press("x")
    assert_equal 0, screen.state.calls
    screen.press("a")
    assert_equal 1, screen.state.calls
  end

  test "a symbol block given to on(change:) calls that method of the app" do
    screen = start do
      state a: 0, n: 0
      def bump = state.n += 1
      on(change: :a, &:bump)
      on("a") { state.a += 1 }
      view { label "" }
    end
    assert_equal 1, screen.press("a").state.n
  end

  test "an element of a set changed in place is one change" do
    screen = start do
      state tags: Set[[1]], calls: 0
      on(change: :tags) { state.calls += 1 }
      on("a") { state.tags.first << 2 }
      view { label "" }
    end
    screen.press("a", "x")
    assert_equal 1, screen.state.calls
  end

  test "a key of a hash changed in place is one change" do
    screen = start do
      state map: { [1] => :a }, calls: 0
      on(change: :map) { state.calls += 1 }
      on("a") { state.map.keys.first << 2 }
      view { label "" }
    end
    screen.press("a", "x")
    assert_equal 1, screen.state.calls
  end

  test "a NaN that stays inside a data, set or hash is not a change" do
    screen = start do
      state box: Data.define(:x).new(x: Float::NAN), set: Set[[Float::NAN]], map: Hash.new(Float::NAN), calls: 0
      on(change: %i[box set map]) { state.calls += 1 }
      view { label "" }
    end
    assert_equal 0, screen.press("x", "y").state.calls
  end

  # Before Ruby 4.0, a set looks the other's elements up in itself, by stale hashes.
  test "a set that looks up by its stale hashes settles too" do
    stale = Class.new(Set) do
      def ==(other) = size == other.size && other.all? { |item| include?(item) }
    end
    screen = start do
      state tags: stale[[1]], calls: 0
      on(change: :tags) { state.calls += 1 }
      on("a") { state.tags.first << 2 }
      view { label "" }
    end
    screen.press("a", "x")
    assert_equal 1, screen.state.calls
  end


  test "changes inside structs and data with members named like methods count" do
    team = Struct.new(:members)
    student = Data.define(:class)
    screen = start do
      state team: team.new([]), student: student.new([]), seen: []
      on(change: %i[team student]) { |value| state.seen << value.to_h.values.first.dup }
      on("a") { state.team[:members] << 1 }
      on("b") { state.student.class << 2 }
      view { label "" }
    end
    assert_equal [[1], [2]], screen.press("a", "b").state.seen
  end

  test "a hash's default changed in place counts as a change" do
    screen = start do
      state counts: Hash.new([]), calls: 0
      on(change: :counts) { state.calls += 1 }
      on("a") { state.counts[:a] << 1 }
      view { label "" }
    end
    assert_equal 1, screen.press("a", "x").state.calls
  end

  test "hashes with default procs, or that are their own default, stay unchanged" do
    screen = start do
      own = {}
      own.default = own
      state made: Hash.new { |hash, key| hash[key] = [] }, own: own, calls: 0
      on(change: %i[made own]) { state.calls += 1 }
      view { label "" }
    end
    assert_equal 0, screen.press("x", "y").state.calls
  end

  test "a state changed by the view runs its block before the screen is shown" do
    screen = start do
      state selected: nil, note: "none"
      on(change: :selected) { |selected| state.note = "selected #{selected}" }
      view do
        state.selected ||= 0
        label state.note
      end
    end
    assert_equal "selected 0", screen.to_s.rstrip
  end

  test "a view that keeps changing watched state stops being built, without an error" do
    screen = start do
      state count: 0, calls: 0
      on(change: :count) { state.calls += 1 }
      view { label state.count += 1 }
    end
    max = Kudamono::Runtime::MAX_BUILDS
    assert_equal [max, max - 1], [screen.state.count, screen.state.calls]
    screen.press("x")
    assert_equal 2 * max, screen.state.count
  end

  test "a focus asked for by a block that the view's change ran is settled" do
    screen = start do
      state ready: false
      on(change: :ready) { focus :b }
      view do
        state.ready = true
        horizontal { %i[a b].each { |name| button(name, name: name) {} } }
      end
    end
    assert screen.app.focused?(:b)
    screen.press(:enter)
    assert screen.app.focused?(:b)
  end

  test "the view does not run again after a block it set off has quit" do
    screen = start do
      state ready: false, runs: 0
      on(change: :ready) { quit }
      view do
        state.runs += 1
        state.ready = true
        label ""
      end
    end
    assert_false screen.running?
    assert_equal 1, screen.state.runs
  end
end
