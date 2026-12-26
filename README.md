# Kudamono

[![Gem Version](https://badge.fury.io/rb/kudamono.svg)](https://rubygems.org/gems/kudamono)
[![Release](https://github.com/kaiquekandykoga/kudamono/actions/workflows/release.yml/badge.svg)](https://github.com/kaiquekandykoga/kudamono/actions/workflows/release.yml)

A compact terminal UI framework for Ruby. You declare state, key bindings,
timers and a view; Kudamono draws the view again after every event and writes
only what changed. It has no runtime dependencies and needs Ruby 3.2 or newer.

![A file browser made with Kudamono: a list of files on the left, the text of the selected one on the right](docs/screenshot.png)

That is `examples/files.rb`, about 240 lines of Ruby.

The view is made of eight primitives: the layouts `vertical`, `horizontal`,
`grid` and `overlay`, and the widgets `label`, `input`, `button` and `draw`. Everything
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
| `chart.rb`     | Charts made with `draw`, a timer that can be paused, and a `theme` |
| `chat.rb`      | Messages that scroll and stay at the end, a multiline input, and `after` |
| `table.rb`     | A table to edit, with an input for each field of each record  |
| `steps.rb`     | An inline app that prints each step it has finished above itself with `say` |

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
| `on(*keys, help: "text") { }` | Also describes the binding; see Showing the keys           |
| `on(change: :name) { \|value, before\| }` | Runs when `state.name` has changed; see Changes to the state |
| `every(seconds, if: nil) { }` | Timer, which runs only while the condition holds; see Timers |
| `theme(accent: :cyan, ...)` | Names colours; see Themes                                    |
| `view { }`                 | Describes the screen from the state                           |
| `run(inline: false, mouse: false)` | Takes over the terminal until `quit`; returns the app, whose own `run` starts it again with its state; `mouse:` may also be `:hover`; see Running |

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
| `after(seconds) { }` | Run the block once, later; see Timers                      |
| `say(text)`     | Print a text above an inline app, for good; see Running         |
| `help`          | The described keys that work now; see Showing the keys          |
| `suspend { }`   | Give the terminal back while the block runs, for example to an editor |
| `copy(text)`    | Put the text on the clipboard, in terminals that allow it (OSC 52) |
| `focus(:name)`  | Focus the input, button or layout called `name`, if the view has it; `focus(nil)` blurs |
| `focused?(:name)` | Whether it has focus; `focused?(nil)` is whether nothing has  |
| `hovered?(:name)` | Whether the pointer is over it, with `run(mouse: :hover)`; `hovered?(:name, index)` is about one child of a layout |
| `scroll(:name, by)` | Scroll a `vertical` that has `scroll:`, by a number of rows or a key such as `:page_up` |

To run another program, such as an editor, `suspend` the app. The terminal is as it was
before the app while the block runs, and then the app is drawn again. Ctrl+C goes to
that program, and doesn't end the app. `suspend` returns what the block does:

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

`say` prints above an inline app what should stay: the finished steps of an installer, or
the messages of a chat. It goes into the scrollback of the terminal, and the app is drawn
again below it. It takes what a `label` does, or a block with view words:

```ruby
say "Built #{file}", fg: :green
say { horizontal(gap: 1) { label "✓", fg: :green; label file } }
```

What you say before `run`, or between two runs, comes out when it starts, and what you say just before `quit` is
still printed. Without `inline: true` there is nothing above the app, so `say` raises.
As with the view, a block should only describe: outside of a run it is called twice if the app has a `theme :light`
or `:dark`.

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
layout was clicked, or to drag, see Focus and keys of a layout. While the mouse is on, most terminals
select text only with Shift or Option held. An inline app has no mouse.

With `mouse: :hover`, the terminal also reports where the pointer is, for `hovered?`:

```ruby
label file, bg: (:bright_black if hovered?(:files, index))
```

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

### Timers

`every` runs its block again and again. With `if:`, only while a condition holds: a lambda, or
the name of a state or of a method. When it becomes true again, the interval starts anew.

```ruby
every(0.1, if: :loading) { state.frame += 1 }
```

`after` is a method of the app that runs its block once. It returns an object with
`cancel`, which makes a search that waits until the typing stops:

```ruby
on(change: :query) do
  @search&.cancel
  @search = after(0.3) { state.found = search(state.query) }
end
```

As with `post`, call it on the app's own thread, but not in the view. What is still waiting
when the app quits is dropped.

### Layouts

The view itself is a `vertical` that fills the screen. Layouts nest freely.

| Word | Meaning |
| ---- | ------- |
| `vertical(scroll_to: nil, count: nil, scroll: false) { }` | Children top to bottom; `scroll_to: index` keeps that child in view when they don't all fit; `count:` is for long lists; `scroll:` lets the user scroll |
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
- `help:`: see Showing the keys.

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
- `:drag` runs as the mouse is dragged, from a press on the layout until the button is let go. Its block
  gets the column and the row of the pointer, counted from the top left cell of the layout. That
  makes panes that can be resized: `horizontal(keys: { drag: ->(x, _) { state.split = x } })`.

#### Scrolling

With `scroll: true`, a `vertical` with a `name:` can be scrolled row by row, whatever is in it, such as one long
text:

```ruby
vertical(name: :readme, scroll: true, grow: 1) { label state.text }
```

- While the focus is on it or inside it, it takes `:up`, `:down`, `:page_up`, `:page_down`, `:home`
  and `:end`, and the wheel of the mouse. A key that can't scroll it further goes on to what is
  around it, and then to your bindings.
- `scroll: :end` starts at the end and stays there as content is added, as a log or a chat
  should. Scrolling up lets go of the end, and scrolling back down to it holds on again.
- `scroll(:readme, :page_down)` scrolls it from anywhere, for example while an input has the
  focus: `on(:page_up, :page_down) { |key| scroll :messages, key }`. A number is one of rows. It also works before `run`,
  and in the event that brings the list into the view.
- When the focus moves to a widget inside it, or a key block calls `focus` on it again, that widget is scrolled into sight. So is the cursor of an
  input as you type. The focused widget also stays in sight when the list around it is sorted or gets rows above, and
  when the terminal gets smaller, unless you have scrolled away from it.
- It has a place in the order of Tab, like any layout with a name, so the first one in the view starts with the
  focus. To start in an input instead, call `focus` before `run`, or `focus(:message) if focused?(nil)` in the view.
- It goes with `count:`, but not with `scroll_to:`, which is for lists with a selection.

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
| `label value, align: :left, wrap: true` | Text; `align` is `:left`, `:center` or `:right`; `wrap: false` cuts lines that are too long, `:ellipsis` cuts them with a "…" at the end, and `:middle` in the middle, for paths |
| `input :name, name: nil, placeholder: "", mask: nil, multiline: false { \|value\| }` | Text field editing `state.name`, or another object given as `in:`; `name:` is for `focus`, and is the name of the state if you give none; `mask: true` or `"*"` hides it; the block runs on Enter |
| `button value, name: nil { }` | Runs the block on Enter or Space; `name:` is for `focus` and `focused?` |
| `draw { \|area\| }` | Cells to write on, for charts and the like |

With `in:`, an `input` edits something else than the state: a value of a hash, an item of an array, or an
attribute of any object that can read and write it, such as a struct. So there can be one for each
record of a list:

```ruby
state.todos.each { |todo| input :title, in: todo }
```

The focus and the cursor go with the object, also when the list is sorted. If your app
replaces its objects by new ones, give the input a `name:` that stays the same. As with other changes,
`on(change:)` notices edits in hashes, arrays and structs, but not inside other objects.

The cursor of an `input` starts at the end of its text, also each time the input
comes back after leaving the view. When your app changes the text, the cursor moves
to the end of the new one. Otherwise it stays where the user left it, also while
another widget has the focus or an `overlay` covers the input. So an `on(change:)`
block that rewrites what is being typed, for example to upcase it, moves the cursor
to the end; one that leaves the text equal doesn't.

With `multiline: true`, an `input` holds several lines, wraps them, and is as high as they
are, unless it has a `height:` or `grow:`; then it scrolls. Enter starts a new line. If
it has a block, Enter runs that, and Alt+Enter starts a new line, as does Shift+Enter in
terminals that can tell it from Enter. Tabs stay in the text, each drawn as one space:

```ruby
input :message, multiline: true, height: 5
```

A `label` with several looks takes an array. What is in it is joined, and an array inside it is a
text with a style of its own:

```ruby
label ["Press ", ["q", bold: true, fg: :cyan], " to quit"]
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

The block of `draw` runs when the screen is painted, once the size is known, and writes text at a
column and a row. What is outside the area is cut off. It may run more than once, so it should only
draw. Give it a `height:`, a `width:` or `grow:`, as it has no size of its own:

```ruby
draw height: 1, fg: :green do |area|
  state.loads.last(area.width).each_with_index do |load, x|
    area.write(x, 0, "▁▂▃▄▅▆▇█"[(load * 7).round], fg: (:red if load > 0.8))
  end
end
```

### Sizes and styles

Every layout and widget takes:

- `width:`, `height:`: a fixed size in cells, rounded down. When space is short, a
  fixed size is kept and the other widgets get what is left, as long as all the fixed
  ones fit. The same goes for the fixed columns and rows of a grid, and for what is in its `:auto` ones. A size of 0 hides the
  widget: it takes no space and no gap, and nothing in it can have the focus.
- `min_width:`, `max_width:`, `min_height:`, `max_height:`: bounds for the size that it would
  have otherwise, such as `grow: 1, max_width: 30` for a sidebar. A minimum wins over a maximum, and is kept
  like a fixed size when space is short.
- `grow:`: a weight for sharing the leftover space of a `vertical` or
  `horizontal`. A growing widget starts from zero size; a fixed size wins over
  `grow`. Cells of a grid ignore it, and in an `overlay` it means to fill it.
- `fg:`, `bg:`: `:black`, `:red`, `:green`, `:yellow`, `:blue`, `:magenta`,
  `:cyan`, `:white`, their `:bright_` forms, `0..255` or `"#rrggbb"`.
- `bold:`, `dim:`, `italic:`, `underline:`, `reverse:`: `true` or `false`.
- `link:`: a URL to open when the text is clicked, in terminals that support it (OSC 8).

Children don't inherit the style of a layout: it colours the border and title,
and `bg:` also fills the area behind the children.

### Themes

`theme` names colours, which `fg:` and `bg:` then take everywhere:

```ruby
theme accent: :cyan, muted: :bright_black
theme :light, accent: :blue

view do
  vertical(title: "Files", fg: :accent) { ... }
end
```

The colours of `theme :light` and `theme :dark` replace the others where the terminal has such a
background. Kudamono asks the terminal, and takes it to be dark if it doesn't answer. A theme can also
redefine a colour, such as `theme red: "#ff5f5f"`, and `nil` is the terminal's own.

### Showing the keys

`help:` says what a key does, for `on` and, as a hash, for a layout:

```ruby
on("q", :esc, help: "quit") { quit }

view do
  vertical name: :files, keys: { ... }, help: { %i[up down] => "move", enter: "open" } do ... end
  label help.map { |keys, text| "#{keys.first}: #{text}" }.join("  "), dim: true
end
```

`help` returns the keys that work now, with their texts: those of the layouts around the
focus, the innermost first, and then those of the app. So a footer or a `?` screen can't go out of date. A key that something
further in uses is left out, such as `"q"` while an input has the focus. The keys in the `help:` of a layout needn't be
in its `keys:`, so it can also describe what a button or an input inside it does.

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
Most terminals send the same for Enter with and without Shift or Ctrl. In those known to support the
kitty keyboard protocol, which are kitty, Ghostty, WezTerm, foot, Alacritty, Rio, iTerm2 and Warp,
Kudamono turns it on, which tells them apart. There Ctrl also works on keyboard layouts without Latin letters. That doesn't work inside tmux or screen.

An emoji made of several code points, such as `"👍🏽"`, is one key.

`on` also takes ranges, such as `on(:f1..:f12)`, a printable key as a symbol or a number,
such as `on(:q)` or `on(1..9)`, the space as `:space`, and the others as strings, such as
`on("enter")` or `on("\n")`. `on("ctrl_/")` is `on(:ctrl_underscore)`, as `on(:ctrl_6)` is `on(:ctrl_caret)` and `on("ctrl_]")` is
`on(:ctrl_right_bracket)`. `on(:shift_a)` is `on("A")`. `on(:ctrl_h)` is `on(:backspace)`, and so on for the pairs above, but a range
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
| `input` | Printable keys, `:left`, `:right`, `:home`, `:end`, `:ctrl_a`, `:ctrl_e`, `:backspace`, `:delete`, `:ctrl_u` (delete to the start), `:ctrl_w`, `:alt_backspace` or `:ctrl_backspace` (delete the word before the cursor), `:ctrl_delete` or `:alt_delete` (delete to the end of the next word), `:ctrl_left` and `:ctrl_right` or with Alt, `:alt_b` and `:alt_f` (move by a word), `:enter` (with a block), pasted text, `:ctrl_underscore` (undo, also Ctrl+/), `:ctrl_y` (redo), the moves with Shift (select), `:ctrl_x` and `:ctrl_c` (cut and copy what is selected) |
| `input` with `multiline: true` | Also `:up` and `:down`, except on the first and the last row, `:enter`, `:alt_enter`, `:shift_enter`; `:home`, `:end` and `:ctrl_u` stay on the line, and `:ctrl_home` and `:ctrl_end` go to the ends of the text |
| `button` | `:enter`, `" "` |
| `vertical` with `scroll:` | `:up`, `:down`, `:page_up`, `:page_down`, `:home`, `:end`, while they can scroll it |

Typing over a selection replaces it, and dragging with the mouse selects too, also past the edges of the input. Ctrl+C copies only while something
is selected, and then ends the selection, so pressing it twice always quits. What a `mask:`
hides is never copied. With nothing to undo or redo, those keys go on to your bindings. When the app
changes the text itself, or a named input goes on to another object, there is nothing left to undo.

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
`click(3, 1)`, and so does `hover("Save")`, which only moves the pointer there. `drag("│", [30, 2])` drags
from one place to another. `copied` is the text that was last given to `copy`. Pass `inline: true` to
`start` to get only the rows that an inline app takes; `said` is then the text of all that it said.
Pass `background: :light` for an app with a `theme :light`.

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
