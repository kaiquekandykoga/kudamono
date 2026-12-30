# frozen_string_literal: true

require "app_helper"

class WindowTest < AppTestCase
  def watcher(&extra)
    start do
      state got: [], text: ""
      on(:focus) { |key| state.got += [key] }
      on(:blur) { |key| state.got += [key] }
      on("g g") { state.got += [:gg] }
      on { |key| state.got += [[:other, key]] }
      view { vertical(keys: { blur: -> { state.got += [:layout] } }) { input :text } }
      instance_exec(&extra) if extra
    end
  end

  test "the blocks for :focus and :blur get the window's news, and nothing else does" do
    ui = watcher.press(:blur, :focus)
    assert_equal %i[blur focus], ui.state.got
    assert_equal "", ui.state.text
  end

  test "it does not end a sequence that is being typed" do
    ui = start do
      state got: []
      on("g g") { state.got += [:gg] }
      on(:blur) { state.got += [:blur] }
      view { label "x" }
    end
    assert_equal %i[blur gg], ui.press("g", :blur, "g").state.got
  end

  test "without a block for it, it is dropped, not left to the catch-all" do
    ui = start do
      state got: []
      on { |key| state.got += [key] }
      view { label "x" }
    end
    assert_equal [], ui.press(:focus, :blur).state.got
  end
end
