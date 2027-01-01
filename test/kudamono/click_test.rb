# frozen_string_literal: true

require "app_helper"

class ClickTest < AppTestCase
  # Notes what a double and a triple click ask of it.
  class Words < Kudamono::Widgets::Label
    def initialize(log)
      super("words here")
      @log = log
    end

    def select_word(x, y) = @log << [:word, x, y]
    def select_line(x, y) = @log << [:line, x, y]
  end

  def words
    log = []
    app = Kudamono.app do
      state got: []
      view do
        vertical(keys: { double_click: ->(index) { state.got += [index] } }) do
          label "above"
          kudamono.add(Words.new(log))
        end
      end
    end
    [start(app), log]
  end

  test "a double click selects a word and runs :double_click with the child's index" do
    ui, log = words
    ui.double_click(2, 1)
    assert_equal [[:word, 2, 1]], log
    assert_equal [1], ui.state.got
  end

  test "the third click selects the line, and the fourth starts over" do
    ui, log = words
    ui.double_click(2, 1)
    ui.advance(0.4)
    send_press(ui)
    send_press(ui)
    send_press(ui)
    assert_equal [%i[word line word], [1, 1]], [log.map(&:first), ui.state.got]
  end

  # A press as the terminal reports it, counted with the ones before.
  def send_press(ui)
    ui.instance_variable_get(:@runtime).press(Kudamono::Keys::Mouse.new(:click, 2, 1))
  end

  test "clicks more than 0.4 s apart, or at other cells, are single ones" do
    ui, log = words
    send_press(ui)
    ui.advance(0.41)
    send_press(ui)
    ui.instance_variable_get(:@runtime).press(Kudamono::Keys::Mouse.new(:click, 3, 1))
    send_press(ui)
    assert_equal [], log
  end

  test "click never makes a double one, however often it is called" do
    ui, log = words
    3.times { ui.click(2, 1) }
    assert_equal [], log
    ui.double_click("words")
    assert_equal [[:word, 0, 1]], log
  end

  test "a double click runs the button's block for each press" do
    ui = start do
      state got: []
      view do
        vertical(keys: { double_click: -> { state.got += [:double] } }) do
          button("Go") { state.got += [:go] }
        end
      end
    end
    assert_equal %i[go go double], ui.double_click("Go").state.got
  end

  def menu
    start do
      state got: [], text: "abc"
      on { |key| state.got += [key] }
      view do
        vertical(keys: { right_click: ->(i) { state.got += [[:right, i]] },
                         middle_click: ->(i) { state.got += [[:middle, i]] },
                         click: ->(i) { state.got += [[:click, i]] } }) do
          button("Go", name: :go) { state.got += [:go] }
          input :text
          label "row"
        end
      end
    end
  end

  test "a right or middle click focuses what is under it, presses nothing and runs its keys" do
    ui = menu
    ui.right_click("row")
    ui.middle_click("Go")
    assert_equal [[:right, 2], [:middle, 0]], ui.state.got
    assert_true ui.app.focused?(:go)
    ui.right_click("abc")
    assert_true ui.app.focused?(:text)
  end

  test "a right click leaves an input's cursor alone, and no drag follows it" do
    ui = menu
    ui.click("abc")
    ui.right_click(2, 1)
    ui.instance_variable_get(:@runtime).press(Kudamono::Keys::Mouse.new(:drag, 3, 1))
    ui.type("|")
    assert_equal "|abc", ui.state.text
  end

  test "right_click and middle_click are no keys" do
    ui = menu
    ui.press(:right_click, :middle_click, :double_click)
    assert_equal [], ui.state.got
  end

  def report(ui, *event) = ui.instance_variable_get(:@runtime).press(Kudamono::Keys::Mouse.new(*event))

  test "the wheel, a drag elsewhere, a key or a paste between presses make the next one the first" do
    between = {
      wheel: ->(ui) { report(ui, :down, 2, 1) },
      sideways: ->(ui) { report(ui, :left, 2, 1) },
      drag: ->(ui) { report(ui, :drag, 4, 1) },
      key: ->(ui) { ui.press(:esc) },
      text: ->(ui) { ui.type("x") },
      paste: ->(ui) { ui.paste("x") }
    }
    between.each do |name, event|
      ui, log = words
      send_press(ui)
      event.call(ui)
      send_press(ui)
      assert_equal [], log, name.to_s
    end
  end

  test "a move, a drag at the same cell, the window and the background, timers and posts don't" do
    ui, log = words
    send_press(ui)
    report(ui, :move, 4, 1)
    report(ui, :drag, 2, 1)
    runtime = ui.instance_variable_get(:@runtime)
    runtime.press(Kudamono::Keys::Window.new(false))
    runtime.press(Kudamono::Keys::Background.new(true))
    ui.app.post { nil }
    ui.deliver
    ui.advance(0.1)
    send_press(ui)
    assert_equal [:word], log.map(&:first)
  end
end
