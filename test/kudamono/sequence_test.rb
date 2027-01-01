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

  def help_line(ui) = ui.app.help.map { |keys, text| "#{keys.join("/")}:#{text}" }.join(",")

  test "help leaves out a sequence with a bound start, in the same table or further in" do
    ui = start do
      on("g") {}
      on("g g", help: "never") {}
      on("h h") {}
      on("h h e", help: "never either") {}
      on("h x", help: "fine") {}
      view do
        vertical(keys: { "a" => -> {}, "a a" => -> {} }, help: { "a a" => "own" }) do
          vertical(keys: { "c c" => -> {} }) { button("b") {} }
        end
      end
    end
    assert_equal "h x:fine", help_line(ui)
  end

  test "an undescribed or inner binding hides an outer sequence, a dropped or outer one doesn't" do
    ui = start do
      on("g", help: "go") {}
      on("d d", help: "dropped start") {}
      on("d")
      on("c c e", help: "never") {}
      view do
        vertical(keys: { "g x" => -> {} }, help: { "g x" => "inner" }) do
          vertical(keys: { "c c" => -> {} }) { button("b") {} }
        end
      end
    end
    assert_equal "g x:inner,d d:dropped start", help_line(ui)
  end

  test "while waiting, help leaves out a sequence with a longer bound start" do
    ui = start do
      on("g g") {}
      on("g g e", help: "never") {}
      on("g x", help: "fine") {}
      view { label "x" }
    end
    assert_equal "g x:fine", help_line(ui.press("g"))
  end

  # A sequence waits in a layer that a dialog then covers.
  def covered(&extra)
    app = Kudamono.app do
      state dialog: false
      on("x", help: "cut") {}
      view do
        overlay do
          vertical(keys: { "g g" => -> {} }, help: { "g g" => "top" }) { button("under") {} }
          button("ok") {} if state.dialog
        end
      end
    end
    app.class_eval(&extra) if extra
    ui = start(app).press("g")
    ui.state.dialog = true
    ui.deliver
  end

  test "help is the normal one once nothing can continue the sequence pending" do
    assert_equal "x:cut", help_line(covered)
  end

  test "help stays empty while an undescribed sequence can still go on" do
    assert_equal "", help_line(covered { on("g y") {} })
  end

  test "pressing each sequence that help lists runs its block" do
    app = Kudamono.app do
      state got: []
      on("g", help: "go") { state.got += ["go"] }
      on("g g", help: "unreachable") { state.got += ["unreachable"] }
      on("h h", help: "top") { state.got += ["top"] }
      on("h h e", help: "unreachable too") { state.got += ["unreachable too"] }
      view do
        vertical(keys: { "z z" => -> { state.got += ["zz"] } }, help: { "z z" => "zz" }) { button("b") {} }
      end
    end
    listed = start(app).app.help
    assert_equal %w[zz go top], listed.map(&:last)
    listed.each { |keys, text| assert_equal [text], start(app).press(keys.first).state.got }
  end

  test "help leaves out a binding that a longer sequence further in waits past" do
    app = Kudamono.app do
      state got: []
      on("g g", help: "never") { state.got += ["app"] }
      on("g h", help: "fine") { state.got += ["fine"] }
      view do
        vertical(keys: { "g g x" => -> { state.got += ["inner"] } }, help: { "g g x" => "inner" }) { button("b") {} }
      end
    end
    assert_equal "g g x:inner,g h:fine", help_line(start(app))
    assert_equal [], start(app).press("g", "g").state.got
    assert_equal ["inner"], start(app).press("g g x").state.got
    assert_equal ["fine"], start(app).press("g h").state.got
  end

  test "help leaves out an outer layout's sequence that an inner layout waits past" do
    app = Kudamono.app do
      state got: []
      view do
        vertical(name: :outer, keys: { "g g" => -> { state.got += ["outer"] } }, help: { "g g" => "outer" }) do
          vertical(keys: { "g g x" => -> {} }) { button("in") {} }
          button("beside") {}
        end
      end
    end
    inside = start(app).press(:tab)
    assert_equal "", help_line(inside)
    assert_equal [], inside.press("g", "g").state.got

    # Not from outside the layout with the longer one: on the outer layout or beside.
    [[], %i[tab tab]].each do |keys|
      outside = start(app).press(keys)
      assert_equal "g g:outer", help_line(outside)
      assert_equal ["outer"], outside.press("g g").state.got
    end
  end

  test "while waiting, help leaves out a sequence that an inner layout waits past" do
    ui = start(width: 40) do
      state got: []
      on("g g", help: "never") { state.got += ["app"] }
      on("g h", help: "fine") { state.got += ["fine"] }
      view do
        vertical(keys: { "g g" => -> {} }, help: { "g g" => "never either" }) do
          vertical(keys: { "g g x" => -> { state.got += ["inner"] } }, help: { "g g x" => "inner" }) { button("b") {} }
        end
      end
    end.press("g")
    assert_equal "g g x:inner,g h:fine", help_line(ui)
    assert_equal [], ui.press("g").state.got
    assert_equal ["inner"], ui.press("x").state.got
  end

  test "help keeps a sequence when the longer one is in the same table or further out" do
    app = Kudamono.app do
      state got: []
      on("g g", help: "app") { state.got += ["app"] }
      on("g g y") {}
      view do
        vertical(keys: { "h h x" => -> {} }) do
          vertical(keys: { "h h" => -> { state.got += ["own"] }, "h h y" => -> {} }, help: { "h h" => "own" }) do
            button("b") {}
          end
        end
      end
    end
    assert_equal "h h:own,g g:app", help_line(start(app))
    assert_equal ["own"], start(app).press("h h").state.got
    assert_equal ["app"], start(app).press("g g").state.got
  end

  # An inner layout binds "g g", described or not, and two further out describe it.
  def shadowed(described)
    Kudamono.app do
      state got: []
      on("g g", help: "app") { state.got += ["app"] }
      on("g h", help: "fine") { state.got += ["fine"] }
      view do
        vertical(keys: { "g g" => -> {} }, help: { "g g" => "outer" }) do
          inner = { keys: { "g g" => -> { state.got += ["inner"] } } }
          inner[:help] = { "g g" => "inner" } if described
          vertical(**inner) { button("b") {} }
        end
      end
    end
  end

  test "help leaves out a sequence that something further in binds" do
    { true => "g g:inner,g h:fine", false => "g h:fine" }.each do |described, listed|
      assert_equal listed, help_line(start(shadowed(described), width: 40))
      assert_equal ["inner"], start(shadowed(described)).press("g g").state.got
    end
  end

  test "while waiting, help leaves out a sequence that something further in binds" do
    { true => "g g:inner,g h:fine", false => "g h:fine" }.each do |described, listed|
      ui = start(shadowed(described), width: 40).press("g")
      assert_equal listed, help_line(ui)
      assert_equal ["inner"], ui.press("g").state.got
    end
  end

  # The wait of the inner layout gets past the start that the middle one binds.
  def past(start_of)
    Kudamono.app do
      state got: []
      on("#{start_of} e", help: "app") { state.got += ["app"] }
      view do
        vertical(keys: { start_of => -> { state.got += ["middle"] } }) do
          vertical(keys: { "#{start_of} x" => -> {} }) { button("b") {} }
        end
      end
    end
  end

  test "help lists a sequence whose bound start a wait further in gets past" do
    ["g g", "g"].each do |start_of|
      assert_equal "#{start_of} e:app", help_line(start(past(start_of)))
      assert_equal ["app"], start(past(start_of)).press("#{start_of} e").state.got
    end
    # Not so when the start is bound further in than the wait.
    assert_equal "", help_line(start do
      on("g g e", help: "never") {}
      view { vertical(keys: { "g g x" => -> {} }) { vertical(keys: { "g g" => -> {} }) { button("b") {} } } }
    end)
  end

  test "while waiting, help lists a sequence whose bound start a wait further in gets past" do
    ui = start(past("g g")).press("g")
    assert_equal "g g e:app", help_line(ui)
    assert_equal ["app"], ui.press("g", "e").state.got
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
