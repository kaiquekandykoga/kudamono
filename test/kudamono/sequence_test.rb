# frozen_string_literal: true

require "app_helper"

class SequenceTest < AppTestCase
  test "on with two keys runs once both are pressed, and gets the sequence" do
    ui = start do
      state got: []
      on("g g") { |key| state.got += [key] }
      view { label "x" }
    end
    assert_equal [], ui.press("g").state.got
    assert_equal ["g g"], ui.press("g").state.got
  end

  test "a sequence is written in one canonical way" do
    assert_equal "ctrl_x ctrl_s", Kudamono::Context.binding_key("ctrl_X ctrl_s")
    assert_equal "space A", Kudamono::Context.binding_key("space shift_a")
    assert_equal " ", Kudamono::Context.binding_key(" ")
    assert_predicate Kudamono::Context.binding_key("g g"), :frozen?
  end

  def keyed(&extra)
    start do
      state got: [], text: ""
      on("g g") { state.got += ["gg"] }
      on("g x y") { state.got += ["gxy"] }
      on("ctrl_x ctrl_c") { state.got += ["cc"] }
      on { |key| state.got += [key] }
      view { label "x" }
      instance_exec(&extra) if extra
    end
  end

  test "a sequence of three waits twice" do
    assert_equal ["gxy"], keyed.press("g", "x", "y").state.got
  end

  test "a key that doesn't go on ends the wait and is handled afresh" do
    ui = keyed.press("g", "z")
    assert_equal ["z"], ui.state.got
    assert_equal ["z", "gg"], ui.press("g", "g").state.got
  end

  test "the key that ends a wait can start the next one" do
    assert_equal ["cc"], keyed.press("g", :ctrl_x, :ctrl_c).state.got
  end

  test "Escape only ends the wait" do
    ui = keyed.press("g", :esc)
    assert_equal [], ui.state.got
    assert_equal [:esc], ui.press(:esc).state.got
  end

  test "a key with modifiers falls back to its plain one within a sequence" do
    ui = start do
      state got: []
      on("g enter") { state.got += ["ok"] }
      view { label "x" }
    end
    assert_equal ["ok"], ui.press("g", :shift_enter).state.got
  end

  test "a defaulted key can start a sequence, and works when the sequence isn't followed" do
    ui = keyed.press(:ctrl_x, :ctrl_c)
    assert_equal ["cc"], ui.state.got
    assert_true ui.running?
    assert_false ui.press(:ctrl_c).running?
  end

  test "a paste ends the wait" do
    ui = keyed.press("g").paste("hi").press("g")
    assert_equal [], ui.state.got
    assert_equal ["gg"], ui.press("g").state.got
  end

  test "a click ends the wait" do
    ui = keyed.press("g").click(0, 0).press("g")
    assert_equal [], ui.state.got
  end

  test "an exact binding runs at once, though a sequence starts with the key" do
    ui = keyed { on("g") { state.got += ["g"] } }
    assert_equal ["g", "g"], ui.press("g", "g").state.got
  end

  test "a focused input takes the first key, and never starts the sequence" do
    ui = keyed { view { input :text } }
    ui.press("g", "g")
    assert_equal "gg", ui.state.text
    assert_equal [], ui.state.got
  end

  test "once waiting, the sequence comes before the focused widget" do
    ui = keyed do
      on("ctrl_g g") { state.got += ["found"] }
      view { input :text }
    end
    ui.press(:ctrl_g, "g")
    assert_equal ["found"], ui.state.got
    assert_equal "", ui.state.text
  end

  def nested
    start do
      state got: []
      on("g g") { state.got += ["app"] }
      on("g a") { state.got += ["app a"] }
      view do
        vertical(keys: { "g g" => ->(key) { state.got += ["outer #{key}"] } }) do
          vertical(keys: { "g g" => -> { state.got += ["inner"] } }) { button("b") {} }
        end
      end
    end
  end

  test "the innermost layout's sequence comes first, then those further out and the bindings" do
    assert_equal ["inner"], nested.press("g g").state.got
    assert_equal ["app a"], nested.press("g a").state.got
  end

  test "a layout gets the sequence, and runs its exact key before waiting" do
    ui = start do
      state got: []
      view do
        vertical(keys: { "a b" => ->(key) { state.got += [key] }, "c" => -> { state.got += ["c"] },
                         "c d" => -> { state.got += ["cd"] } }) { button("b") {} }
      end
    end
    assert_equal ["a b", "c"], ui.press("a", "b", "c").state.got
  end

  test "a layout waits for a sequence before it scrolls with the key" do
    ui = start(height: 3) do
      state got: []
      view do
        vertical(name: :list, scroll: true, keys: { "down x" => -> { state.got += ["x"] } }) do
          10.times { |i| label "row #{i}" }
        end
      end
    end
    assert_equal ["x"], ui.press(:down, "x").state.got
    assert_include ui.to_s, "row 0"
  end

  def helping
    start(width: 40) do
      on("g g", help: "top") {}
      on("g e", help: "end") {}
      on("x", help: "cut") {}
      view do
        label help.map { |keys, text| "#{keys.join("/")}:#{text}" }.join(",")
        input :text if state.typing
      end
      state typing: false, text: ""
    end
  end

  test "help lists sequences like keys" do
    assert_include helping.to_s, "g g:top,g e:end,x:cut"
  end

  test "while waiting, help lists only the sequences that can follow" do
    ui = helping.press("g")
    assert_equal "g g:top,g e:end", ui.to_s.lines.first.strip
    assert_include ui.press(:esc).to_s, "x:cut"
  end

  test "help leaves out a sequence whose first key something further in takes" do
    ui = helping
    ui.state.typing = true
    assert_equal "", ui.deliver.to_s.lines.first.strip
  end

  test "help leaves out a key that a sequence further in starts with" do
    ui = start(width: 40) do
      on("g", help: "go") {}
      on("a", help: "add") {}
      view do
        vertical(keys: { "g x" => -> {} }, help: { "g x" => "exit" }) do
          button("b") {}
        end
        label help.map { |keys, text| "#{keys.join("/")}:#{text}" }.join(",")
      end
    end
    assert_include ui.to_s, "g x:exit,a:add"
  end

  test "press takes a sequence, and still passes other texts on unchanged" do
    ui = start do
      state got: []
      on("ctrl_x ctrl_s") { state.got += ["save"] }
      on { |key| state.got += [key] }
      view { label "x" }
    end
    assert_equal ["save", "hello world"], ui.press("ctrl_x ctrl_s", "hello world").state.got
  end
end
