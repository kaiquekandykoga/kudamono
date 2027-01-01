# frozen_string_literal: true

require "app_helper"

# Recalling what was submitted with up and down.
class InputRecallTest < AppTestCase
  APP = Kudamono.app do
    state line: "", sent: [], log: []
    on(:up, :down) { |key| state.log << key }
    on(:f1) { state.line = "from the app" }
    view do
      input(:line, history: true) do |value|
        state.sent << value
        state.line = ""
      end
    end
  end

  private

  # Submits each of `lines`.
  def submitted(*lines, app: APP)
    ui = start(app)
    lines.each do |line|
      ui.type(line)
      ui.press(:enter)
    end
    ui
  end

  def line(ui, *keys) = ui.press(*keys).state.line

  public

  test "up shows what was submitted before, and down what came after" do
    ui = submitted("one", "two")
    assert_equal "two", line(ui, :up)
    assert_equal "one", line(ui, :up)
    assert_equal "two", line(ui, :down)
    assert_equal "", line(ui, :down)
    assert_equal [], ui.state.log
  end

  test "down after the newest brings back the draft" do
    ui = submitted("one")
    ui.type("dra")
    assert_equal "one", line(ui, :up)
    assert_equal "dra", line(ui, :down)
  end

  test "with nothing further that way the key goes on" do
    ui = submitted
    ui.press(:up, :down)
    assert_equal %i[up down], ui.state.log
    ui.type("one")
    ui.press(:enter, :down, :up, :up)
    assert_equal %i[up down down up], ui.state.log
    assert_equal "one", ui.state.line
  end

  test "the cursor goes to the end" do
    assert_equal "one|", line(submitted("one"), :up, "|")
  end

  test "recalling is one step to undo" do
    ui = submitted("one")
    ui.type("d")
    ui.press(:up)
    assert_equal "d", line(ui, :ctrl_underscore)
  end

  test "an edit ends the recall and makes the text the draft" do
    ui = submitted("one", "two")
    ui.press(:up, :up, "!")
    assert_equal "two", line(ui, :up)
    assert_equal "one!", line(ui, :down)
  end

  test "a change by the app ends the recall" do
    ui = submitted("one", "two")
    ui.press(:up, :up, :f1)
    assert_equal "two", line(ui, :up)
    assert_equal "from the app", line(ui, :down)
  end

  test "submitting ends the recall" do
    ui = submitted("one", "two")
    ui.press(:up, :up, :enter)
    assert_equal "one", line(ui, :up)
    assert_equal "two", line(ui, :up)
  end

  test "undoing ends the recall" do
    ui = submitted("one", "two")
    ui.press(:up, :ctrl_underscore)
    assert_equal "two", line(ui, :up)
  end

  test "neither empty nor repeated values are remembered" do
    ui = submitted("one", "", "one")
    assert_equal "one", line(ui, :up)
    ui.press(:up)
    assert_equal %i[up], ui.state.log
  end

  test "a masked input remembers nothing" do
    app = Kudamono.app do
      state line: ""
      view { input(:line, history: true, mask: true) { state.line = "" } }
    end
    assert_equal "", line(submitted("secret", app: app), :up)
  end

  test "an array is read and appended to, with the value added before the block runs" do
    app = Kudamono.app do
      state line: "", past: [:old, "a\e[31mb"], seen: nil
      view do
        input(:line, history: state.past) do
          state.seen = state.past.dup
          state.line = ""
        end
      end
    end
    ui = start(app)
    assert_equal "ab", line(ui, :up)
    assert_equal "old", line(ui, :up)
    ui.press(:down, :down)
    ui.type("new")
    ui.press(:enter)
    assert_equal [:old, "a\e[31mb", "new"], ui.state.seen
  end

  test "an array value equal to the newest is not added again" do
    app = Kudamono.app do
      state line: "", past: [:old]
      view { input(:line, history: state.past) { nil } }
    end
    ui = start(app)
    ui.type("old")
    ui.press(:enter)
    assert_equal [:old], ui.state.past
  end

  test "up to 1000 are kept for true, but the app's array is never trimmed" do
    app = Kudamono.app do
      state line: "", own: (1..1000).map(&:to_s)
      view do
        input(:line, history: true) { state.line = "" }
      end
    end
    ui = start(app)
    1001.times { |index| ui.type(index.to_s).press(:enter) }
    ui.press(*[:up] * 1001)
    assert_equal "1", ui.state.line

    app = Kudamono.app do
      state line: "", own: (1..1000).map(&:to_s)
      view { input(:line, history: state.own) { nil } }
    end
    ui = start(app)
    ui.type("more")
    ui.press(:enter)
    assert_equal 1001, ui.state.own.size
  end

  test "without a block nothing is remembered" do
    app = Kudamono.app do
      state line: "", past: []
      view { input(:line, history: state.past) }
    end
    ui = start(app)
    ui.type("a")
    ui.press(:enter)
    assert_equal [], ui.state.past
  end

  test "false and nil are no history, and anything else is refused" do
    [nil, false].each do |none|
      app = Kudamono.app do
        state line: ""
        view { input(:line, history: none) { state.line = "" } }
      end
      assert_equal "", line(submitted("a", app: app), :up)
    end
    assert_raise(ArgumentError) do
      Kudamono::Widgets::Input.new(:line, state: { line: "" }, memory: {}, history: 3)
    end
  end

  test "in a multiline input only the first and last rows recall" do
    app = Kudamono.app do
      state body: "", past: ["old", "x\ny"]
      view { input :body, multiline: true, history: state.past }
    end
    ui = start(app)
    assert_equal "x\ny", ui.press(:up).state.body
    # On the last of two rows, up moves to the one above first.
    assert_equal "x\ny", ui.press(:up).state.body
    assert_equal "old", ui.press(:up).state.body
    assert_equal "x\ny", ui.press(:down).state.body
    assert_equal "", ui.press(:down).state.body
  end

  test "up and down with shift never recall" do
    app = Kudamono.app do
      state body: "", past: ["old", ""]
      view { input :body, multiline: true, history: state.past }
    end
    ui = start(app)
    ui.press(:up, :shift_up, :shift_down)
    assert_equal "old", ui.press(:up).state.body
  end

  test "help lists up and down only when they recall" do
    app = Kudamono.app do
      state line: ""
      on(:up, help: "older") { nil }
      view { input(:line, history: true) { state.line = "" } }
    end
    ui = start(app)
    assert_equal [[[:up], "older"]], ui.app.help
    ui.type("a")
    ui.press(:enter)
    assert_equal [], ui.press(:left).app.help
  end

  test "a line break in an entry of the app's is a space in a one-line input, not so in the draft" do
    app = Kudamono.app do
      state line: "dra", text: "", sent: ["a\nb"]
      view do
        input(:line, history: state.sent) { state.line = "" }
        input :text, multiline: true, history: state.sent
      end
    end
    ui = start(app)
    assert_equal "a b", line(ui, :up)
    assert_equal "dra", line(ui, :down)
    ui.press(:up, :enter)
    assert_equal ["a\nb"], ui.state.sent
    ui.app.focus(:text)
    ui.deliver.press(:up)
    assert_equal "a\nb", ui.state.text
  end
end
