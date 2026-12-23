# frozen_string_literal: true

require "test_helper"

class FieldTest < Test::Unit::TestCase
  def field(target, name) = Kudamono::Field.new(target, name)

  def write(target, name, value) = field(target, name)[name] = value

  test "reads and writes a hash key as given, a missing one reading as nil" do
    hash = { "title" => "a" }
    assert_equal "a", field(hash, "title")[:any]
    assert_nil field(hash, :title)[:any]
    write(hash, :title, "b")
    assert_equal({ "title" => "a", title: "b" }, hash)
  end

  test "reads and writes an index inside an array" do
    names = %w[a b]
    assert_equal "b", field(names, 1)[1]
    write(names, 0, "z")
    assert_equal %w[z b], names
    [2, -1, "0", :first, nil].each do |index|
      error = assert_raise(ArgumentError, index.inspect) { field(names, index) }
      assert_include error.message, "index"
    end
  end

  test "reads and writes an object through its public reader and writer" do
    item = Struct.new(:title).new("a")
    assert_equal "a", field(item, "title")[nil]
    write(item, :title, "b")
    assert_equal "b", item.title
  end

  test "refuses an object without both, saying what is missing" do
    secret = Class.new do
      private

      attr_accessor :title
    end
    [Data.define(:title).new("a"), Struct.new(:name).new, Object.new, BasicObject.new, secret.new, nil].each do |target|
      error = assert_raise(ArgumentError) { field(target, :title) }
      assert_match(/\Ainput :title needs an object with title and title=, not /, error.message)
    end
    assert_raise(ArgumentError) { field(Struct.new(:title).new, 3) }
  end

  test "is told apart by the object and the field, the same from one build to the next" do
    one = { title: "a" }
    assert_equal field(one, :title).identity, field(one, :title).identity
    assert_equal field(one, :title).identity.hash, field(one, :title).identity.hash
    assert_not_equal field(one, :title).identity, field(one.dup, :title).identity
    assert_not_equal field(one, :title).identity, field(one, :body).identity
    item = Struct.new(:title).new
    assert_equal field(item, :title).identity, field(item, "title").identity
  end
end
