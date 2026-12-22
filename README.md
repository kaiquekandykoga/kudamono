# Kudamono

A compact terminal UI framework for Ruby. You declare state, key bindings,
timers and a view; Kudamono draws the view again after every event and writes
only what changed. It has no runtime dependencies and needs Ruby 3.2 or newer.

## Install

The gem is not published yet. Build it from a checkout:

```sh
gem build kudamono.gemspec
gem install ./kudamono-0.1.0.gem
```

## A counter in 60 seconds

Save this as `counter.rb` and run `ruby counter.rb`:

```ruby
require "kudamono"

Counter = Kudamono.app do
  title "Counter"
  state count: 0

  on("+", :up) { state.count += 1 }
  on("-", :down) { state.count -= 1 }
  on("q", :esc) { quit }

  view do
    box title: "Counter", border: :round, fg: :cyan do
      text state.count, align: :center, bold: true
    end
    text "+/- to change, q to quit", dim: true
  end
end

Counter.run if $PROGRAM_NAME == __FILE__
```

More in `examples/`: `ruby -Ilib examples/todo.rb`.

## Reference

### Defining an app

`Kudamono.app do ... end` returns a subclass of `Kudamono::App`, so
`class Counter < Kudamono::App` with the same words works too.
`Kudamono.run do ... end` defines an app and runs it. Helpers are plain methods,
and they may call widget words, which makes them components.

| Class word                 | Meaning                                                       |
| -------------------------- | ------------------------------------------------------------- |
| `title "name"`             | Terminal title                                                |
| `state name: default, ...` | Declares state; each app instance gets its own copy           |
| `on(*keys) { \|key\| }`      | Binds keys; with no keys, catches every unhandled key         |
| `every(seconds) { }`       | Timer                                                         |
| `view { }`                 | Describes the screen from the state                           |
| `run`                      | Takes over the terminal until `quit`; returns the app         |

Subclasses inherit all of these.

| Inside blocks   | Meaning                                                         |
| --------------- | --------------------------------------------------------------- |
| `state.name`    | Read or write state (`state[:name]` too); unknown names raise   |
| `quit`          | Leave the app                                                   |
| `focus(:name)`  | Focus the list or input bound to `name`; `focus(nil)` blurs     |
| `focused?(:name)` | Whether it has focus                                          |

### Widgets

The view is a column that fills the screen.

| Word | Meaning |
| ---- | ------- |
| `text value, align: :left, wrap: true` | Text; `align` is `:left`, `:center` or `:right` |
| `column(gap: 0) { }` | Children top to bottom |
| `row(gap: 0) { }` | Children side by side |
| `box(title: nil, border: :single, padding: 0) { }` | Bordered column; borders are `:single`, `:round`, `:double`, `:thick` |
| `spacer` | Takes the leftover space (`grow: 1`) |
| `list :name, items { \|item, index\| }` | Selectable rows; `state.name` is the index; the block runs on Enter |
| `input :name, placeholder: "", mask: nil { \|value\| }` | Text field editing `state.name`; `mask: true` or `"*"` hides it; the block runs on Enter |
| `progress value` | Bar for a value from 0.0 to 1.0 |
| `table rows, header: nil` | Columns sized to their content |

Every widget also takes:

- `width:`, `height:`: a fixed size.
- `grow:`: a weight for sharing leftover space along the row or column. A
  growing widget starts from zero size; a fixed size wins over `grow`.
- `fg:`, `bg:`: `:black`, `:red`, `:green`, `:yellow`, `:blue`, `:magenta`,
  `:cyan`, `:white`, their `:bright_` forms, `0..255` or `"#rrggbb"`.
- `bold:`, `dim:`, `italic:`, `underline:`, `reverse:`: `true` or `false`.

A box's style colours only its border and title. A `progress` in a row takes the
whole width unless given `width:` or `grow:`.

### Keys

Printable keys are strings (`"a"`, `"+"`, `" "`). The others are symbols:

- `:enter`, `:tab`, `:shift_tab`, `:esc`, `:backspace`, `:delete`, `:insert`
- `:up`, `:down`, `:left`, `:right`, `:home`, `:end`, `:page_up`, `:page_down`
- `:f1` to `:f12`
- `:ctrl_a` to `:ctrl_z` (Ctrl+I is `:tab`, Ctrl+M is `:enter`, Ctrl+H is
  `:backspace`), `:ctrl_space`
- `:alt_x` and so on, including `:alt_enter`, `:alt_space`, `:alt_backspace`

Modifiers on arrows and other special keys are ignored.

A key goes to the focused widget first, then to your bindings, then to the
defaults (Tab and Shift+Tab move focus, Ctrl+C quits), then to `on { |key| }`.
A focused input therefore receives `"q"` before your `on("q")` does.

| Focused | Keys it uses |
| ------- | ------------ |
| `list`  | `:up`, `:down`, `:home`, `:end`, `:page_up`, `:page_down`, `:enter` (with a block) |
| `input` | Printable keys, `:left`, `:right`, `:home`, `:end`, `:ctrl_a`, `:ctrl_e`, `:backspace`, `:delete`, `:ctrl_u` (delete to the start), `:enter` (with a block) |

## Testing your app

`Kudamono::Testing` runs an app without a terminal, through the same code:

```ruby
require "test/unit"
require "kudamono/testing"
require_relative "counter"

class CounterTest < Test::Unit::TestCase
  test "counts" do
    screen = Kudamono::Testing.start(Counter, width: 40, height: 10)
    screen.press("+", "+", :down)

    assert_equal 1, screen.state.count
    assert_match "Counter", screen.to_s
  end
end
```

The screen also has `type("text")`, `advance(seconds)` for timers,
`resize(width, height)` and `running?`.

## Development

```sh
bin/setup                  # install development dependencies
bundle exec rake test      # run the tests
bin/console                # irb with Kudamono loaded
```

See `AGENTS.md` for the rules of the codebase.

## License

[BSD 3-Clause](LICENSE.txt)
