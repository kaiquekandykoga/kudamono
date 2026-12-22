# Kudamono

[![Gem Version](https://badge.fury.io/rb/kudamono.svg)](https://rubygems.org/gems/kudamono)
[![Release](https://github.com/kaiquekandykoga/kudamono/actions/workflows/release.yml/badge.svg)](https://github.com/kaiquekandykoga/kudamono/actions/workflows/release.yml)

A compact terminal UI framework for Ruby. You declare state, key bindings,
timers and a view; Kudamono draws the view again after every event and writes
only what changed. It has no runtime dependencies and needs Ruby 3.2 or newer.

The view is made of seven primitives: the layouts `vertical`, `horizontal`,
`grid` and `overlay`, and the widgets `label`, `input` and `button`. Everything
else is a helper method that combines them.

## Install

```sh
gem install kudamono    # or, in an app with a Gemfile: bundle add kudamono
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
    vertical title: "Counter", border: :round, fg: :cyan do
      label state.count, align: :center, bold: true
    end
    horizontal gap: 1 do
      button("-") { state.count -= 1 }
      button("+") { state.count += 1 }
      label "q to quit", dim: true
    end
  end
end

Counter.run if $PROGRAM_NAME == __FILE__
```

More in `examples/`, run with `ruby -Ilib examples/todo.rb`:

| Example        | Shows                                                         |
| -------------- | ------------------------------------------------------------- |
| `counter.rb`   | State, key bindings and buttons                               |
| `signup.rb`    | A form: inputs aligned by a grid, buttons, moving focus       |
| `todo.rb`      | A selectable, scrolling list made of labels                   |
| `search.rb`    | A list filtered as you type with `on(change:)`, and a dialog in an `overlay` |
| `dashboard.rb` | Panels, progress bars, a table and a timer                    |
| `output.rb`    | The output of a command as it arrives: `post`, `screen` and `on(:paste)` |

## Reference

### Defining an app

`Kudamono.app do ... end` returns a subclass of `Kudamono::App`, so
`class Counter < Kudamono::App` with the same words works too.
`Kudamono.run do ... end` defines an app and runs it. Helpers are plain methods,
and they may call widget words, which makes them components.

| Class word                 | Meaning                                                       |
| -------------------------- | ------------------------------------------------------------- |
| `title "name"`             | Terminal title                                                |
| `state name: default, ...` | Declares state; each app instance gets its own copy, see State |
| `on(*keys) { \|key\| }`      | Binds keys, also ranges of them (or `:paste`); with no keys, catches every unhandled key |
| `on(change: :name) { \|value, before\| }` | Runs when `state.name` has changed; see Changes to the state |
| `every(seconds) { }`       | Timer                                                         |
| `view { }`                 | Describes the screen from the state                           |
| `run`                      | Takes over the terminal until `quit`; returns the app, whose own `run` starts it again with its state |

Subclasses inherit all of these. There, `on("q")` without a block drops an inherited binding,
and `on` alone drops the inherited catch-all.

A block may also be a symbol that names a method of the app, private ones included:
`on("s", &:save)` or `vertical(&:sidebar)`. The method gets the arguments it requires.

| Inside blocks   | Meaning                                                         |
| --------------- | --------------------------------------------------------------- |
| `state.name`    | Read or write state (`state[:name]` too); unknown names raise   |
| `screen.width`, `screen.height` | The size of the terminal in cells; the view runs again when it is resized |
| `quit`          | Leave the app                                                   |
| `redraw`        | Paint every cell next time, not only the ones that changed      |
| `post { }`      | Run the block on the app's thread, then draw; see Background work |
| `focus(:name)`  | Focus the input or button called `name`, if the view has it; `focus(nil)` blurs |
| `focused?(:name)` | Whether it has focus; `focused?(nil)` is whether nothing has  |

If another program has written over the screen, `redraw` repairs it, for
example from a key, or after an editor. It also puts the terminal back into the mode
that the app needs, and sets its title again:

```ruby
on(:ctrl_l) { redraw }
on("e") { system("vim", "notes.txt"); redraw }
```

A block may run another app, such as `on("e") { Editor.run }`. The first one waits,
and is drawn again when the other has quit.

### State

Each app instance starts with copies of the defaults: of strings, arrays, hashes, sets,
structs and `Data`, and of what is in them. Any other object is shared by all instances,
so make one that can change in `initialize`:

```ruby
state player: nil

def initialize
  state.player = Player.new
end
```

### Changes to the state

`on(change:)` takes the name of a state, or an array of names. Its block runs
with the new value and the one before it:

```ruby
on(change: :query) { |query| state.found = search(query) }
on(change: %i[name email]) { state.message = "" }
```

It runs after the keys, posts or timers that made the change, and before the
screen is drawn. It doesn't matter what made the change: an `input` edits the
state too, so this is also how to follow what is typed in one.

- Values are compared, so `state.items << item` is a change, and assigning an
  equal value is not. A change inside an object that is not a string, array,
  hash, set, struct or `Data` goes unnoticed.
- Several changes to a state before the block runs count as one.
- With an array of names, the block runs once for each that changed.
- A block may change the state, which runs the blocks for what it changed. If
  that never settles, Kudamono raises an error.
- Default values are not changes, and nothing runs after `quit`.
- As with keys, a later block for the same name replaces the earlier one.

### Layouts

The view itself is a `vertical` that fills the screen. Layouts nest freely.

| Word | Meaning |
| ---- | ------- |
| `vertical(scroll_to: nil) { }` | Children top to bottom; `scroll_to: index` keeps that child in view when they don't all fit |
| `horizontal { }` | Children side by side |
| `grid(columns:, rows: []) { }` | Children in cells, left to right, then top to bottom |
| `overlay(align: :center, valign: :center) { }` | Children on top of each other, the last one uppermost |

Every layout also takes:

- `gap:`: cells between children, rounded down, except in an `overlay`. A grid can set `column_gap:` and `row_gap:`
  separately.
- `border:`: `:single`, `:round`, `:double` or `:thick`.
- `title:`: text on the top border; the border is `:single` unless you choose one.
- `padding:`: cells between the edge or border and the children, rounded down.

A grid's `columns:` and `rows:` are either a number of equal parts or an array
with one size for each:

```ruby
grid columns: 3 do ... end                  # three equal columns
grid columns: [:auto, :grow] do ... end     # as wide as its content, then the rest
grid columns: [20, :grow], rows: [1, :grow] # sizes in cells
```

Rows that aren't listed are `:auto`. For rows to `:grow`, the grid itself needs
a height to share, usually by giving it `grow: 1`.

The first child of an `overlay` fills it, and the others float over it at their
natural size, hiding what is below them. That makes a dialog:

```ruby
view do
  overlay grow: 1 do
    vertical(title: "Todo") { ... }
    if state.confirming
      vertical title: "Delete it?", padding: 1 do
        button("Yes") { delete }
        button("No") { state.confirming = false }
      end
    end
  end
end
```

- `align:` is `:left`, `:center` or `:right`, and `valign:` is `:top`, `:center`
  or `:bottom`. They place every child that doesn't fill the overlay; nest
  overlays to use several places at once.
- `width:` and `height:` set the size of a child, and `grow: 1` makes one fill
  the overlay.
- Focus stays in the uppermost child that has an input or a button, and goes back
  to where it was when that child goes away. A child with only labels, such as a
  notice, doesn't take it.
- Your key bindings still run while a dialog is open; check the state in them if
  they shouldn't.

### Widgets

| Word | Meaning |
| ---- | ------- |
| `label value, align: :left, wrap: true` | Text; `align` is `:left`, `:center` or `:right` |
| `input :name, placeholder: "", mask: nil { \|value\| }` | Text field editing `state.name`; `mask: true` or `"*"` hides it; the block runs on Enter |
| `button value, name: nil { }` | Runs the block on Enter or Space; `name:` is for `focus` and `focused?` |

The cursor of an `input` starts at the end of its text, also each time the input
comes back after leaving the view. When your app changes the text, the cursor moves
to the end of the new one. Otherwise it stays where the user left it, also while
another widget has the focus or an `overlay` covers the input. So an `on(change:)`
block that rewrites what is being typed, for example to upcase it, moves the cursor
to the end; one that leaves the text equal doesn't.

A `label` draws the colours in its text, so `label "\e[32mok\e[0m"` is a green "ok".
They go on top of the label's own style, which `\e[0m` returns to, and each label
starts afresh. Any other escape sequence is removed and never reaches the terminal, but
the ones that move the cursor along a line or to the next one count as the spaces or the
line break they make.
Most commands print colours only when asked to, for example with `--color=always`.

A button without a `name:` is recognised between renders by the lines its block and
its `button` call are on, and its position among the buttons from there. Its label may change freely,
but give it a unique `name:` when buttons made by a loop or a helper can be
reordered, or appear and disappear, so that focus follows the right one.

A button fills the width it is given; put it in a `horizontal` to keep it compact.

### Sizes and styles

Every layout and widget takes:

- `width:`, `height:`: a fixed size in cells, rounded down. When space is short, a
  fixed size is kept and the other widgets get what is left, as long as all the fixed
  ones fit. The same goes for the fixed columns and rows of a grid. A size of 0 hides the
  widget: it takes no space, and nothing in it can have the focus.
- `grow:`: a weight for sharing the leftover space of a `vertical` or
  `horizontal`. A growing widget starts from zero size; a fixed size wins over
  `grow`. Cells of a grid ignore it, and in an `overlay` it means to fill it.
- `fg:`, `bg:`: `:black`, `:red`, `:green`, `:yellow`, `:blue`, `:magenta`,
  `:cyan`, `:white`, their `:bright_` forms, `0..255` or `"#rrggbb"`.
- `bold:`, `dim:`, `italic:`, `underline:`, `reverse:`: `true` or `false`.

Children don't inherit the style of a layout: it colours the border and title,
and `bg:` also fills the area behind the children.

### Building your own widgets

A helper method that uses these words is a widget. A progress bar is two labels
sharing a line by weight:

```ruby
def bar(value, colour)
  horizontal do
    label "", bg: colour, grow: value
    label "", bg: :bright_black, grow: 1 - value
  end
end
```

To push widgets apart, put `label "", grow: 1` between them. A selectable list is
a `vertical` of labels, with `reverse:` on the selected one and `scroll_to:` its
index; see `examples/todo.rb`. A table is a grid of `:auto` columns; see
`examples/dashboard.rb`.

### Keys

Printable keys are strings (`"a"`, `"+"`, `" "`). The others are symbols:

- `:enter`, `:tab`, `:shift_tab`, `:esc`, `:backspace`, `:delete`, `:insert`
- `:up`, `:down`, `:left`, `:right`, `:home`, `:end`, `:page_up`, `:page_down`
- `:f1` to `:f12`
- `:ctrl_a` to `:ctrl_z` (Ctrl+I is `:tab`, Ctrl+J is `:enter`, Ctrl+M is
  `:enter`, Ctrl+H is `:backspace`), `:ctrl_space`, `:ctrl_backslash`,
  `:ctrl_right_bracket`, `:ctrl_caret`, `:ctrl_underscore` (also Ctrl+/)
- `:alt_x` and so on, including `:alt_enter`, `:alt_tab`, `:alt_space`, `:alt_backspace`
  and, with Ctrl too, `:alt_ctrl_x`

Modifiers on arrows and other special keys are ignored. An emoji made of several code points,
such as `"👍🏽"`, is one key.

`on` also takes ranges, such as `on(:f1..:f12)`, a printable key as a symbol or a number,
such as `on(:q)` or `on(1..9)`, the space as `:space`, and the others as strings, such as
`on("enter")` or `on("\n")`. `on(:ctrl_h)` is `on(:backspace)`, and so on for the pairs above, but a range
such as `on(:ctrl_a..:ctrl_z)` leaves those out. The block always gets the key as listed
here.

Pasted text is not read as key presses. It goes to the focused input, which
inserts it on one line, without the line breaks at its end and without submitting. Otherwise it goes to
`on(:paste) { |text| }`, and without one it is dropped. It never reaches
`on { |key| }`. A terminal without bracketed paste still sends pasted text as
keys.

However slowly it arrives, a paste stays in one piece. If the terminal never says
where it ends, press Ctrl+C, an arrow or Backspace, or any key after a pause of a
second: that ends the paste, and keys work again.

```ruby
on(:paste) { |text| state.lines += text.lines(chomp: true) }
```

A key goes to the focused widget first, then to your bindings, then to the
defaults (Tab and Shift+Tab move focus, and so does `:alt_tab`, which is Shift+Tab on
the Linux console; Ctrl+C quits), then to `on { |key| }`.
A focused input therefore receives `"q"` before your `on("q")` does.

| Focused | Keys it uses |
| ------- | ------------ |
| `input` | Printable keys, `:left`, `:right`, `:home`, `:end`, `:ctrl_a`, `:ctrl_e`, `:backspace`, `:delete`, `:ctrl_u` (delete to the start), `:ctrl_w` (delete the word before the cursor), `:enter` (with a block), pasted text |
| `button` | `:enter`, `" "` |

### Background work

`post { }` is a method of the app. It hands a block to the app's own thread.
The block runs like a key block, and then the screen is drawn again. `post`
returns at once. You can call it from any thread or signal handler.

```ruby
def follow(io)
  @reader = Thread.new do
    io.each_line(chomp: true) { |line| post { state.lines << line } }
    post { state.note = "done" }
  end
end
```

Change state only inside `post`. Then state is only ever changed on one thread,
and you need no locks.

`run` doesn't stop your threads or processes. Stop what you started when it
returns.

Posts made before `run` run once it starts. Posts made after `quit` are
dropped, until the app is run again.

To quit cleanly on `TERM`, you need the instance:

```ruby
app = Counter.new
Signal.trap("TERM") { app.post { quit } }
app.run
```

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

The screen also has `type("text")`, `paste("text")`, `advance(seconds)` for
timers, `resize(width, height)` and `running?`. `press` takes keys in every form that
`on` does, such as `press("enter")` or `press("a".."c")`.

`app` returns the app, and `deliver` runs the posts that are waiting, then
draws. Posts only run in `deliver`, so tests need no threads:

```ruby
screen.app.post { quit }
screen.deliver

assert_false screen.running?
```

## Development

```sh
bin/setup                  # install development dependencies
bundle exec rake test      # run the tests
bin/console                # irb with Kudamono loaded
```

See `AGENTS.md` for the rules of the codebase.

## Releasing

Every push to `master` runs CI and then publishes the gem to RubyGems.org if
the version in `lib/kudamono/version.rb` is not published yet. To release, bump
the version, update `CHANGELOG.md` and merge. The workflow tags the release
(`vX.Y.Z`) and pushes the gem using
[trusted publishing](https://guides.rubygems.org/trusted-publishing/), so no API
key is stored in GitHub.

## License

[BSD 3-Clause](LICENSE.txt)
