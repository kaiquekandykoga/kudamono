# frozen_string_literal: true

require "app_helper"

class NotifyTest < AppTestCase
  test "notified gives the texts asked for, cleaned, on one line and cut to 200 columns" do
    ui = start do
      on("a") { notify "done\e[31m\nnow" }
      on("b") { notify "#{"x" * 199}\u5b57" }
      on("c") { notify "" }
      view { label "x" }
    end
    assert_equal [], ui.notified
    ui.press("a", "b", "c")
    assert_equal ["done now", "x" * 199, ""], ui.notified
  end

  test "notify returns nil, and does nothing when nothing runs" do
    app = Kudamono.app { view { label "x" } }.new
    assert_nil app.notify("unheard")
  end
end
