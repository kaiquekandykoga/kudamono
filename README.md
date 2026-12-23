# Kudamono

[![Gem Version](https://badge.fury.io/rb/kudamono.svg)](https://rubygems.org/gems/kudamono)
[![Release](https://github.com/kaiquekandykoga/kudamono/actions/workflows/release.yml/badge.svg)](https://github.com/kaiquekandykoga/kudamono/actions/workflows/release.yml)

A compact terminal UI framework for Ruby. You declare state, key bindings,
timers and a view; Kudamono draws the view again after every event and writes
only what changed. It has no runtime dependencies and needs Ruby 3.2 or newer.

![A file browser made with Kudamono: a list of files on the left, the text of the selected one on the right](docs/screenshot.png)

That is `examples/files.rb`, about 150 lines of Ruby.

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
| `files.rb`     | Two panes with a focus and keys of their own, long lists, the mouse, `suspend` and `copy` |
| `picker.rb`    | A fuzzy picker for pipes, drawn below the prompt: `ls \| ruby -Ilib examples/picker.rb` |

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
| `run(inline: false, mouse: false)` | Takes over the terminal until `quit`; returns the app, whose own `run` starts it again with its state; see Running |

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
| `suspend { }`   | Give the terminal back while the block runs, for example to an editor |
| `copy(text)`    | Put the text on the clipboard, in terminals that allow it (OSC 52) |
| `focus(:name)`  | Focus the input, button or layout called `name`, if the view has it; `focus(nil)` blurs |
| `focused?(:name)` | Whether it has focus; `focused?(nil)` is whether nothing has  |

To run another program, such as an editor, `suspend` the app. The terminal is as it was
before the app while the block runs, and then the app is drawn again. `suspend` returns
what the block does:

```ruby
on("e") { suspend { system("vim", "notes.txt") } }
```

If another program has written over the screen, `redraw` repairs it, for example from
a key. It also puts the terminal back into the mode that the app needs, and sets its
title again:

```ruby
on(:ctrl_l) { redraw }
```

A block may run another app, such as `on("e") { Editor.run }`. The first one waits,
and is drawn again when the other has quit.

### Running

`run` fills the screen. With `inline: true` the app is drawn below the prompt instead,
and takes only as many rows as its view needs, up to the height of the terminal. What
was on the screen stays there. When the app quits its rows are erased, and what you
print next takes their place:

```ruby
app = Picker.run(inline: true)
puts app.state.picked
```

`screen` is still the size of the whole terminal. Give a long list a `height:`, or it
takes all of it.

An app also works in a pipe. If stdin or stdout is not a terminal, it uses the
terminal that the command was started from, and leaves your data alone. So
`$stdin.readlines` before `run` reads what is piped in, and what you print after it is
what the next command gets:

```sh
git branch --format="%(refname:short)" | ruby picker.rb | xargs git switch
```

With `mouse: true`, a click focuses the input, button or layout under it. It also
presses the button, or puts the cursor of the input there. The wheel is `:up` and `:down`
for the layouts under the pointer, and then for your bindings. To know which child of a
layout was clicked, see Focus and keys of a layout. While the mouse is on, most terminals
select text only with Shift or Option held. An inline app has no mouse.

Colours given as `"#rrggbb"` become the nearest of the 256 when `COLORTERM` or `TERM`
don't say that the terminal has more. If `NO_COLOR` is set, there are none.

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
| `vertical(scroll_to: nil, count: nil) { }` | Children top to bottom; `scroll_to: index` keeps that child in view when they don't all fit; `count:` is for long lists |
| `horizontal { }` | Children side by side |
| `grid(columns:, rows: []) { }` | Children in cells, left to right, then top to bottom |
| `overlay(align: :center, valign: :center) { }` | Children on top of each other, the last one uppermost |

Every layout also takes:

- `gap:`: cells between children, rounded down, except in an `overlay`. A grid can set `column_gap:` and `row_gap:`
  separately.
- `border:`: `:single`, `:round`, `:double` or `:thick`.
- `title:`: text on the top border; the border is `:single` unless you choose one.
- `padding:`: cells between the edge or border and the children, rounded down.
- `name:` and `keys:`: see Focus and keys of a layout.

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
- Focus stays in the uppermost child that has an input, a button or a layout with a
  `name:`, and goes back to where it was when that child goes away. A child with only
  labels, such as a notice, doesn't take it.
- The bindings made with `on` still run while a dialog is open. Those in the `keys:` of a
  layout below it don't.

#### Focus and keys of a layout

With a `name:`, a layout can have the focus, as an input or a button can: Tab stops there,
and `focus` and `focused?` take its name. It looks the same with it, so show it
yourself. `keys:` are bindings that work while the focus is on the layout or on
anything inside it:

```ruby
vertical name: :files, title: "Files", fg: (:cyan if focused?(:files)), scroll_to: state.file,
         keys: { up: -> { choose(state.file - 1) }, down: -> { choose(state.file + 1) }, "d" => :delete } do
  state.files.each_with_index { |file, index| label file, reverse: index == state.file }
end
```

- The keys are those that `on` takes, also in arrays and ranges, and `:paste`. The values
  are blocks, or symbols that name a method of the app. The block gets the key.
- A `vertical` with a `name:` and `scroll_to:` remembers where it is scrolled to, and moves only
  as far as it must to show that child. Without a name, a child further down is always the
  last one in sight.
- `keys:` without `name:` suits a dialog, whose buttons have the focus:
  `keys: { esc: -> { state.confirming = false } }`.
- `:click` runs when the mouse is clicked on the layout. Its block gets the index of the
  child that was clicked, or `nil` if it was none: `keys: { click: ->(index) { choose(index) if index } }`.

#### Long lists

The view runs after every event, so a list of thousands of children makes each key slow.
With `count:`, the block is called with an index, and only for the children that can be
in sight:

```ruby
vertical count: state.lines.size, scroll_to: state.line, grow: 1 do |index|
  label state.lines[index], wrap: false, reverse: index == state.line
end
```

The block must add one widget each time, at least one cell high. The list scrolls by its own `scroll_to:`,
not by that of a layout around it. Without a `width:` or `grow:` in a `horizontal`, it is as wide as the rows
in sight.

### Widgets

| Word | Meaning |
| ---- | ------- |
| `label value, align: :left, wrap: true` | Text; `align` is `:left`, `:center` or `:right` |
| `input :name, placeholder: "", mask: nil, multiline: false { \|value\| }` | Text field editing `state.name`; `mask: true` or `"*"` hides it; the block runs on Enter |
| `button value, name: nil { }` | Runs the block on Enter or Space; `name:` is for `focus` and `focused?` |

The cursor of an `input` starts at the end of its text, also each time the input
comes back after leaving the view. When your app changes the text, the cursor moves
to the end of the new one. Otherwise it stays where the user left it, also while
another widget has the focus or an `overlay` covers the input. So an `on(change:)`
block that rewrites what is being typed, for example to upcase it, moves the cursor
to the end; one that leaves the text equal doesn't.

With `multiline: true`, an `input` holds several lines, wraps them, and is as high as they
are, unless it has a `height:` or `grow:`; then it scrolls. Enter starts a new line. If
it has a block, Enter runs that, and Alt+Enter starts a new line, as does Shift+Enter in
terminals that can tell it from Enter:

```ruby
input :message, multiline: true, height: 5
```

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
  widget: it takes no space and no gap, and nothing in it can have the focus.
- `grow:`: a weight for sharing the leftover space of a `vertical` or
  `horizontal`. A growing widget starts from zero size; a fixed size wins over
  `grow`. Cells of a grid ignore it, and in an `overlay` it means to fill it.
- `fg:`, `bg:`: `:black`, `:red`, `:green`, `:yellow`, `:blue`, `:magenta`,
  `:cyan`, `:white`, their `:bright_` forms, `0..255` or `"#rrggbb"`.
- `bold:`, `dim:`, `italic:`, `underline:`, `reverse:`: `true` or `false`.
- `link:`: a URL to open when the text is clicked, in terminals that support it (OSC 8).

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
index; see `examples/todo.rb`, or `examples/files.rb` for lists that take the focus. A table is a grid of `:auto` columns; see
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
- the special keys with `alt_`, `ctrl_` and `shift_`, in this order, such as `:shift_up`,
  `:ctrl_left`, `:alt_shift_f3` or `:shift_enter`, if the terminal sends them

A special key with modifiers that nothing takes counts as the one without them: Shift+Up
runs `on(:up)` if there is no `on(:shift_up)`. Only `on { |key| }` gets it as it is.
Most terminals send the same for Enter with and without Shift or Ctrl.

An emoji made of several code points, such as `"👍🏽"`, is one key.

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

A key goes to the focused widget first, then to the `keys:` of the layouts around it, the
innermost first, then to your bindings, then to the
defaults (Tab and Shift+Tab move focus, and so does `:alt_tab`, which is Shift+Tab on
the Linux console; Ctrl+C quits; Ctrl+Z suspends the app until `fg`), then to `on { |key| }`.
A focused input therefore receives `"q"` before your `on("q")` does.

| Focused | Keys it uses |
| ------- | ------------ |
| `input` | Printable keys, `:left`, `:right`, `:home`, `:end`, `:ctrl_a`, `:ctrl_e`, `:backspace`, `:delete`, `:ctrl_u` (delete to the start), `:ctrl_w`, `:alt_backspace` or `:ctrl_backspace` (delete the word before the cursor), `:ctrl_left` and `:ctrl_right` or with Alt, `:alt_b` and `:alt_f` (move by a word), `:enter` (with a block), pasted text |
| `input` with `multiline: true` | Also `:up` and `:down`, except on the first and the last row, `:enter`, `:alt_enter`, `:shift_enter`; `:home`, `:end` and `:ctrl_u` stay on the line |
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

`style_at("Save")` is the style of the first place that shows this text, such as
`screen.style_at("Buy fruit").reverse` for a selected row. `click("Save")` clicks there, and
`scroll("Save", :down)` turns the wheel. All three also take a column and a row, counted from 0:
`click(3, 1)`. `copied` is the text that was last given to `copy`. Pass `inline: true` to
`start` to get only the rows that an inline app takes.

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
