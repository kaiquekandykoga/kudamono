# Reference

Every word, option and key of Kudamono. For a guide with examples of how they go together, see [usage](USAGE.md).

- [Defining an app](#defining-an-app)
  - [Class words](#class-words)
  - [State](#state)
  - [Changes to the state](#changes-to-the-state)
  - [Themes](#themes)
- [Methods of the app](#methods-of-the-app)
- [Running](#running)
  - [Inline apps](#inline-apps)
  - [Pipes](#pipes)
  - [The mouse](#the-mouse)
- [Timers and posts](#timers-and-posts)
- [Options of every layout and widget](#options-of-every-layout-and-widget)
- [Layouts](#layouts)
  - [vertical](#vertical)
  - [horizontal](#horizontal)
  - [grid](#grid)
  - [overlay](#overlay)
  - [Focus and keys of a layout](#focus-and-keys-of-a-layout)
- [Widgets](#widgets)
  - [label](#label)
  - [input](#input)
  - [button](#button)
  - [draw](#draw)
- [Keys](#keys)
  - [Names](#names)
  - [What `on` takes](#what-on-takes)
  - [Sequences](#sequences)
  - [The window](#the-window)
  - [Which binding gets a key](#which-binding-gets-a-key)
  - [Keys of the widgets](#keys-of-the-widgets)
  - [Pasted text](#pasted-text)
- [Kudamono::Testing](#kudamonotesting)
- [Errors](#errors)

## Defining an app

| Call | Meaning |
| ---- | ------- |
| `Kudamono.app { }` | Returns a subclass of `Kudamono::App` made with the class words in the block |
| `class Name < Kudamono::App` | The same, as a class |
| `Kudamono.run(**options) { }` | Defines an app and runs it, with the options of [`run`](#running) |

Helpers are plain methods, and they may call widget words, which makes them components.

A block may also be a symbol that names a method of the app, private ones included: `on("s", &:save)` or
`vertical(&:sidebar)`. The method gets the arguments it requires.

### Class words

| Word | Meaning |
| ---- | ------- |
| `title "name"` | Terminal title |
| `state name: default, ...` | Declares state; see [State](#state) |
| `on(*keys, help: nil) { \|key\| }` | Binds keys, also ranges and [sequences](#sequences) of them, `:paste`, or `:focus` and `:blur`; `help:` describes them for [`help`](#help); see [Keys](#keys) |
| `on { \|key\| }` | Catches every key that nothing else takes |
| `on(change: :name) { \|value, before\| }` | Runs when `state.name` has changed; see [Changes to the state](#changes-to-the-state) |
| `every(seconds, if: nil) { }` | Timer; see [Timers and posts](#timers-and-posts) |
| `theme(accent: :cyan, ...)` | Names colours; see [Themes](#themes) |
| `view { }` | Describes the screen from the state |
| `run(inline: false, mouse: false)` | Makes an instance and runs it; see [Running](#running) |

Subclasses inherit all of these. There, `on("q")` without a block drops an inherited binding, and `on` alone drops the
inherited catch-all.

### State

Read and write state as `state.name` or `state[:name]`. Unknown names raise `NoMethodError`.

Each app instance starts with copies of the defaults: of strings, arrays, hashes, sets, structs and `Data`, and of what is
in them. Any other object is shared by all instances, so make one that can change in `initialize`.

### Changes to the state

`on(change:)` takes the name of a state, or an array of names. Its block runs with the new value and the one before it,
after the keys, posts or timers that made the change, and before the screen is drawn. It doesn't matter what made the
change: an `input` edits the state too.

- Values are compared, so `state.items << item` is a change, and assigning an equal value is not. A change inside an
  object that is not a string, array, hash, set, struct or `Data` goes unnoticed.
- Several changes to a state before the block runs count as one.
- With an array of names, the block runs once for each that changed.
- A block may change the state, which runs the blocks for what it changed. If that never settles, Kudamono raises an
  error.
- Default values are not changes, and nothing runs after `quit`.
- As with keys, a later block for the same name replaces the earlier one.

### Themes

`theme` names colours, which `fg:` and `bg:` then take everywhere.

| Call | Meaning |
| ---- | ------- |
| `theme(name: colour, ...)` | Colours for any background |
| `theme(:light, name: colour, ...)`, `theme(:dark, ...)` | Replace the others where the terminal has such a background |

Kudamono asks the terminal for its background, and takes it to be dark if it doesn't answer. Where the terminal reports
it, the app follows a change between light and dark while it runs. A theme can also redefine a
colour, such as `theme red: "#ff5f5f"`, and `nil` is the terminal's own.

## Methods of the app

They work inside the blocks and in your own methods.

| Method | Meaning |
| ------ | ------- |
| `state` | The [state](#state) |
| `screen.width`, `screen.height` | The size of the terminal in cells; the view runs again when it is resized |
| `quit` | Leaves the app |
| `redraw` | Paints every cell next time, not only the ones that changed |
| `post { }` | Runs the block on the app's thread, then draws; see [Timers and posts](#timers-and-posts) |
| `after(seconds) { }` | Runs the block once, later; see [Timers and posts](#timers-and-posts) |
| `say(text)`, `say { }` | Prints above an inline app, for good; see [Inline apps](#inline-apps) |
| `help` | The described keys that work now; see [help](#help) |
| `suspend { }` | Gives the terminal back while the block runs, for example to an editor |
| `copy(text)` | Puts the text on the clipboard, in terminals that allow it (OSC 52) |
| `notify(text)` | Tells the user, also in another window; see [notify](#notify) |
| `progress(value)` | Shows how far some work is on the tab or in the taskbar; see [progress](#progress) |
| `focus(:name)` | Focuses the input, button or layout called `name`, if the view has it; `focus(nil)` blurs |
| `focused?(:name)` | Whether it has focus; `focused?(nil)` is whether nothing has |
| `hovered?(:name)` | Whether the pointer is over it, with `run(mouse: :hover)`; `hovered?(:name, index)` is about one child of a layout |
| `scroll(:name, by)` | Scrolls a [`vertical`](#vertical) or [`horizontal`](#horizontal) that has `scroll:`, by a number of rows or columns, or a key such as `:page_up` |

#### redraw

It also puts the terminal back into the mode that the app needs, and sets its title again.

#### suspend

The terminal is as it was before the app while the block runs, and then the app is drawn again. Ctrl+C goes to the program
that the block runs, and doesn't end the app. `suspend` returns what the block does.

A block may also run another app. The first one waits, and is drawn again when the other has quit.

#### notify

A notification in the terminals known to show them, which are iTerm2, Ghostty, kitty, WezTerm, foot and Warp, and the bell
in others and inside tmux and screen. The text is put on one line and cut to 200 columns.

#### progress

Takes a number from 0 to 1, `true` when the length isn't known, or `nil` for none. It holds until it is changed, and goes
away with the app. Windows Terminal, ConEmu, Ghostty and iTerm2 from 3.6.6 on show it; elsewhere, and inside tmux and
screen, nothing is sent. It may also be called in the view.

#### help

Returns the described keys that work now, as pairs of an array of keys and their text: those of the layouts around the
focus, the innermost first, and then those of the app. A key that something further in uses is left out, such as `"q"`
while an input has the focus.

Keys are described with `help:`, a text for `on` and a hash for a layout, as in
`help: { %i[up down] => "move", enter: "open" }`. The keys in the `help:` of a layout needn't be in its `keys:`, so it can
also describe what a button or an input inside it does.

While a [sequence](#sequences) waits for its next key, only the sequences that can still follow are returned.

## Running

`run` takes over the terminal until `quit`, and returns the app. The `run` of that instance starts it again with its state.

| Option | Meaning |
| ------ | ------- |
| `inline: false` | `true` draws the app below the prompt instead of filling the screen; see [Inline apps](#inline-apps) |
| `mouse: false` | `true` for clicks, drags and the wheel, `:hover` also for where the pointer is; see [The mouse](#the-mouse) |

Colours given as `"#rrggbb"` become the nearest of the 256 when `COLORTERM` or `TERM` don't say that the terminal has
more. If `NO_COLOR` is set, there are none.

### Inline apps

With `inline: true` the app takes only as many rows as its view needs, up to the height of the terminal. What was on the
screen stays there. When the app quits its rows are erased, and what you print next takes their place.

- `screen` is still the size of the whole terminal. Give a long list a `height:`, or it takes all of it.
- An inline app has no mouse.

`say` prints above an inline app. What it prints goes into the scrollback of the terminal, and the app is drawn again
below it. It takes what a [`label`](#label) does, or a block with view words.

- What you say before `run`, or between two runs, comes out when it starts, and what you say just before `quit` is still
  printed.
- Without `inline: true` there is nothing above the app, so `say` raises.
- As with the view, a block should only describe: outside of a run it is called twice if the app has a `theme :light` or
  `:dark`.

### Pipes

If stdin or stdout is not a terminal, the app uses the terminal that the command was started from, and leaves your data
alone. So `$stdin.readlines` before `run` reads what is piped in, and what you print after it is what the next command
gets.

### The mouse

With `mouse: true`, a click focuses the input, button or layout under it. It also presses the button, or puts the cursor
of the input there. The wheel is `:up` and `:down` for the layouts under the pointer, and then for your bindings. For
`:click`, `:drag` and the others, see [Focus and keys of a layout](#focus-and-keys-of-a-layout).

In an input, a double click selects a word and a triple click the line. The right and the middle button focus what is under
them, but press no button and move no cursor. The sideways wheel only scrolls a `horizontal` with `scroll:`.

While the mouse is on, most terminals select text only with Shift or Option held.

With `mouse: :hover`, the terminal also reports where the pointer is, for `hovered?`.

## Timers and posts

| Call | Runs its block |
| ---- | -------------- |
| `every(seconds, if: nil) { }` | Again and again. A class word |
| `after(seconds) { }` | Once. Returns an object with `cancel` |
| `post { }` | As soon as the app's thread can. Returns at once |

- The `if:` of `every` is a lambda, or the name of a state or of a method. When it becomes true again, the interval starts
  anew.
- Call `after` on the app's own thread, but not in the view. What is still waiting when the app quits is dropped.
- You can call `post` from any thread or signal handler. The block runs like a key block, and then the screen is drawn
  again.
- Posts made before `run` run once it starts. Posts made after `quit` are dropped, until the app is run again.
- `run` doesn't stop your threads or processes.

## Options of every layout and widget

| Option | Meaning |
| ------ | ------- |
| `width:`, `height:` | A fixed size in cells, rounded down |
| `min_width:`, `max_width:`, `min_height:`, `max_height:` | Bounds for the size that it would have otherwise |
| `grow:` | A weight for sharing the leftover space of a `vertical` or `horizontal` |
| `fg:`, `bg:` | `:black`, `:red`, `:green`, `:yellow`, `:blue`, `:magenta`, `:cyan`, `:white`, their `:bright_` forms, `0..255`, `"#rrggbb"`, or a name of the [theme](#themes) |
| `bold:`, `dim:`, `italic:`, `strike:`, `reverse:` | `true` or `false` |
| `underline:` | `true` or `false`, or `:curly`, `:double`, `:dotted` or `:dashed`, which are plain lines in terminals not known to have them |
| `underline_colour:` | A colour as for `fg:`, in the same terminals |
| `link:` | A URL to open when the text is clicked, in terminals that support it (OSC 8) |

- When space is short, a fixed size is kept and the other widgets get what is left, as long as all the fixed ones fit. The
  same goes for the fixed columns and rows of a grid, and for what is in its `:auto` ones.
- A size of 0 hides the widget: it takes no space and no gap, and nothing in it can have the focus.
- A minimum wins over a maximum, and is kept like a fixed size when space is short.
- A growing widget starts from zero size; a fixed size wins over `grow`. Cells of a grid ignore it, and in an `overlay` it
  means to fill it.
- Children don't inherit the style of a layout: it colours the border and title, and `bg:` also fills the area behind the
  children.

## Layouts

The view itself is a `vertical` that fills the screen. Layouts nest freely. Every layout takes the
[options of every widget](#options-of-every-layout-and-widget), and:

| Option | Meaning |
| ------ | ------- |
| `gap:` | Cells between children, rounded down, except in an `overlay` |
| `border:` | `:single`, `:round`, `:double` or `:thick` |
| `title:` | Text on the top border; the border is `:single` unless you choose one |
| `padding:` | Cells between the edge or border and the children, rounded down |
| `name:`, `keys:` | See [Focus and keys of a layout](#focus-and-keys-of-a-layout) |
| `help:` | Describes keys; see [help](#help) |

### vertical

`vertical(scroll_to: nil, count: nil, scroll: false, scrollbar: false) { }` puts its children top to bottom.

| Option | Meaning |
| ------ | ------- |
| `scroll_to:` | The index of a child to keep in view when they don't all fit |
| `scroll:` | `true` lets the user scroll, `:end` also starts at the end and stays there; needs a `name:` |
| `scrollbar:` | `true` shows where it is scrolled to, when not all of it fits |
| `count:` | How many children there are; the block is called with an index, and only for those that can be in sight |

With `scroll_to:`, a `vertical` with a `name:` remembers where it is scrolled to, and moves only as far as it must to show
that child. Without a name, a child further down is always the last one in sight.

With `scroll:`, it scrolls row by row, whatever is in it:

- While the focus is on it or inside it, it takes `:up`, `:down`, `:page_up`, `:page_down`, `:home` and `:end`, and the
  wheel of the mouse. A key that can't scroll it further goes on to what is around it, and then to your bindings.
- With `:end`, scrolling up lets go of the end, and scrolling back down to it holds on again.
- `scroll(:readme, :page_down)` scrolls it from anywhere. A number is one of rows, negative ones going up. It also works
  before `run`, and in the event that brings the list into the view.
- When the focus moves to a widget inside it, or a key block calls `focus` on it again, that widget is scrolled into sight.
  So is the cursor of an input as you type. The focused widget also stays in sight when the list around it is sorted or
  gets rows above, and when the terminal gets smaller, unless you have scrolled away from it.
- It has a place in the order of Tab, like any layout with a name, so the first one in the view starts with the focus. To
  start in an input instead, call `focus` before `run`, or `focus(:message) if focused?(nil)` in the view.
- It goes with `count:`, but not with `scroll_to:`, which is for lists with a selection.

A `scrollbar:` is drawn on the right border, or without one in a column of its own. With `scroll:`, the mouse can drag it, and
a press above or below its thumb goes a page that way.

With `count:`, the block must add one widget each time, at least one cell high. The list scrolls by its own `scroll_to:`,
not by that of a layout around it. Without a `width:` or `grow:` in a `horizontal`, it is as wide as the rows in sight.

### horizontal

`horizontal(scroll: false) { }` puts its children side by side.

With `scroll: true` and a `name:`, the user scrolls it by columns. Its children are then as wide as their content, so give
long labels `wrap: false`. While the focus is on it or inside it, it takes `:left` and `:right`, which go 4 columns, `:home`
and `:end`; a key that can't scroll it further goes on, as in a `vertical`. The sideways wheel scrolls it too, and so does
`scroll(:name, :right)`. Put a `vertical` with `scroll:` inside it to scroll both ways.

As in a `vertical`, the widget that gets the focus and the cursor of an input are scrolled into sight, and stay there when the
terminal gets narrower, unless you have scrolled away from them.

### grid

`grid(columns:, rows: []) { }` puts its children in cells, left to right, then top to bottom.

| Option | Meaning |
| ------ | ------- |
| `columns:`, `rows:` | A number of equal parts, or an array with one size for each: cells, `:auto` for as big as the content, or `:grow` for a share of the rest |
| `column_gap:`, `row_gap:` | Set the two directions of `gap:` separately |

Rows that aren't listed are `:auto`. For rows to `:grow`, the grid itself needs a height to share, usually by giving it
`grow: 1`.

### overlay

`overlay(align: :center, valign: :center) { }` puts its children on top of each other, the last one uppermost. The first
one fills it, and the others float over it at their natural size, hiding what is below them.

- `align:` is `:left`, `:center` or `:right`, and `valign:` is `:top`, `:center` or `:bottom`. They place every child that
  doesn't fill the overlay; nest overlays to use several places at once.
- `width:` and `height:` set the size of a child, and `grow: 1` makes one fill the overlay.
- Focus stays in the uppermost child that has an input, a button or a layout with a `name:`, and goes back to where it was
  when that child goes away. A child with only labels, such as a notice, doesn't take it.
- The bindings made with `on` still run while a dialog is open. Those in the `keys:` of a layout below it don't.

### Focus and keys of a layout

With a `name:`, a layout can have the focus, as an input or a button can: Tab stops there, and `focus` and `focused?` take
its name. It looks the same with it, so show it yourself.

`keys:` are bindings that work while the focus is on the layout or on anything inside it. They also work without a
`name:`, which suits a dialog, whose buttons have the focus.

- The keys are [those that `on` takes](#what-on-takes), also in arrays and ranges, and `:paste`. The values are blocks, or
  symbols that name a method of the app. The block gets the key.
- `:click` runs when the mouse is clicked on the layout. Its block gets the index of the child that was clicked, or `nil`
  if it was none.
- `:double_click`, `:right_click` and `:middle_click` do the same. A double click runs `:click` twice too, before it.
  None of the four runs for a click on the scrollbar of a list that scrolls.
- `:drag` runs as the mouse is dragged, from a press on the layout until the button is let go. Its block gets the column
  and the row of the pointer, counted from the top left cell of the layout.

## Widgets

They take the [options of every widget](#options-of-every-layout-and-widget), and those below.

### label

`label(value, align: :left, wrap: true)` shows a text.

| Option | Meaning |
| ------ | ------- |
| `align:` | `:left`, `:center` or `:right` |
| `wrap:` | `true` breaks lines that are too long, `false` cuts them, `:ellipsis` cuts them with a "…" at the end, and `:middle` in the middle, for paths |

The value may be an array. What is in it is joined, and an array inside it is a text with a style of its own, as in
`["Press ", ["q", bold: true], " to quit"]`.

A `label` draws the colours in its text. They go on top of the label's own style, which `\e[0m` returns to, and each label
starts afresh. Any other escape sequence is removed and never reaches the terminal, but the ones that move the cursor
along a line or to the next one count as the spaces or the line break they make.

### input

`input(:name) { |value| }` is a text field that edits `state.name`. The block runs on Enter.

| Option | Meaning |
| ------ | ------- |
| `in:` | Another object to edit instead of the state: a hash, an array, with an index as the name, or any object that can read and write the attribute, such as a struct |
| `name:` | What `focus` calls it; the name of the state if you give none |
| `placeholder: ""` | Text to show while it is empty |
| `mask: nil` | `true` or a character such as `"*"` hides what is typed |
| `multiline: false` | `true` for several lines |
| `history: nil` | `true`, or an array of the app's own, to bring back what was submitted with `:up` and `:down` |
| `suggest: nil` | A text, or an array of them, to complete what is typed |

**With `in:`**, the focus and the cursor go with the object, also when the list is sorted. If your app replaces its objects
by new ones, give the input a `name:` that stays the same. As with other changes, `on(change:)` notices edits in hashes,
arrays and structs, but not inside other objects.

**The cursor** starts at the end of the text, also each time the input comes back after leaving the view. When your app
changes the text, the cursor moves to the end of the new one. Otherwise it stays where the user left it, also while another
widget has the focus or an `overlay` covers the input. So an `on(change:)` block that rewrites what is being typed, for
example to upcase it, moves the cursor to the end; one that leaves the text equal doesn't.

**With `multiline: true`**, it wraps its lines, and is as high as they are, unless it has a `height:` or `grow:`; then it
scrolls. Enter starts a new line. If it has a block, Enter runs that, and Alt+Enter starts a new line, as does Shift+Enter
in terminals that can tell it from Enter. Tabs stay in the text, each drawn as one space.

**With `history:`**, what Enter submits is remembered, and Up and Down bring it back, and then the draft that was being
typed. Empty texts, repeated ones and those of a `mask:` are left out. `true` keeps up to 1000 for as long as the input is in
the view. An array, such as one in the state, is read and added to, oldest first, so the app can save it. With
`multiline: true` this works from the first and the last row.

**With `suggest:`**, the first of the texts that starts with what is typed is shown dim after it, while the cursor is at the
end. Right or End takes all of it, and Ctrl+Right or Alt+F a word. It doesn't go with `multiline: true`.

**The terminal's cursor** is in the focused input, in its own shape, so that input methods and screen readers find it. An
inline app draws one instead.

**Selecting and undoing**: typing over a selection replaces it, and dragging with the mouse selects too, also past the
edges of the input. Ctrl+C copies only while something is selected, and then ends the selection, so pressing it twice
always quits. What a `mask:` hides is never copied. With nothing to undo or redo, those keys go on to your bindings. When
the app changes the text itself, or a named input goes on to another object, there is nothing left to undo. One undo takes
back what was typed in a row: Enter, and moving the cursor or the focus, start anew.

See [Keys of the widgets](#keys-of-the-widgets) for all its keys.

### button

`button(value, name: nil) { }` runs its block on Enter or Space. `name:` is for `focus` and `focused?`.

A button without a `name:` is recognised between renders by the lines its block and its `button` call are on, and its
position among the buttons from there. Its label may change freely, but give it a unique `name:` when buttons made by a
loop or a helper can be reordered, or appear and disappear, so that focus follows the right one.

A button fills the width it is given; put it in a `horizontal` to keep it compact.

### draw

`draw { |area| }` gives cells to write on, for charts and the like.

| Method of the area | Meaning |
| ------------------ | ------- |
| `area.width`, `area.height` | Its size in cells |
| `area.write(x, y, text, **styles)` | Writes at a column and a row, counted from 0, with the style of the widget and `styles` on top |

What is outside the area is cut off. The block runs when the screen is painted, once the size is known. It may run more
than once, so it should only draw. Give it a `height:`, a `width:` or `grow:`, as it has no size of its own.

## Keys

### Names

Printable keys are strings (`"a"`, `"+"`, `" "`). An emoji made of several code points, such as `"👍🏽"`, is one key. The
others are symbols:

- `:enter`, `:tab`, `:shift_tab`, `:esc`, `:backspace`, `:delete`, `:insert`
- `:up`, `:down`, `:left`, `:right`, `:home`, `:end`, `:page_up`, `:page_down`
- `:f1` to `:f12`
- `:ctrl_a` to `:ctrl_z` (Ctrl+I is `:tab`, Ctrl+J is `:enter`, Ctrl+M is `:enter`, Ctrl+H is `:backspace`),
  `:ctrl_space`, `:ctrl_backslash`, `:ctrl_right_bracket`, `:ctrl_caret`, `:ctrl_underscore` (also Ctrl+/)
- `:alt_x` and so on, including `:alt_enter`, `:alt_tab`, `:alt_space`, `:alt_backspace` and, with Ctrl too, `:alt_ctrl_x`
- the special keys with `alt_`, `ctrl_` and `shift_`, in this order, such as `:shift_up`, `:ctrl_left`, `:alt_shift_f3` or
  `:shift_enter`, if the terminal sends them

A special key with modifiers that nothing takes counts as the one without them: Shift+Up runs `on(:up)` if there is no
`on(:shift_up)`. Only `on { |key| }` gets it as it is.

Most terminals send the same for Enter with and without Shift or Ctrl. In those known to support the kitty keyboard
protocol, which are kitty, Ghostty, WezTerm, foot, Alacritty, Rio, iTerm2 and Warp, Kudamono turns it on, which tells them
apart. There Ctrl also works on keyboard layouts without Latin letters. That doesn't work inside
screen. Inside tmux it does with `set -s extended-keys on` in its configuration.

### What `on` takes

The names above, and also:

| Written as | Example |
| ---------- | ------- |
| A range | `on(:f1..:f12)`, `on(1..9)` |
| A printable key as a symbol or a number | `on(:q)`, `on(1)` |
| The space as a symbol | `on(:space)` |
| A special key as a string | `on("enter")`, `on("\n")` |
| Another name of the same key | `on("ctrl_/")` is `on(:ctrl_underscore)`, `on(:ctrl_6)` is `on(:ctrl_caret)`, `on("ctrl_]")` is `on(:ctrl_right_bracket)`, `on(:shift_a)` is `on("A")` |

`on(:ctrl_h)` is `on(:backspace)`, and so on for the pairs [above](#names), but a range such as `on(:ctrl_a..:ctrl_z)`
leaves those out. The block always gets the key as listed under [Names](#names).

### Sequences

`on("g g")` is for keys pressed one after another, as are `"ctrl_x ctrl_s"` in the `keys:` or `help:` of a layout. The names
are separated by a space, and the space bar is written `space`. The block gets the sequence as a string.

- The first key goes the way of [any key](#which-binding-gets-a-key), so a focused input takes a `"g"` itself. Where a key is
  also bound alone, that runs at once, and the sequence never starts.
- The next key goes to the sequence before anything else. One that doesn't go on with it ends the wait and does what it
  always does, but for `:esc`, which only ends it. So do a click and a paste. There is no time limit.

### The window

`on(:focus)` and `on(:blur)` run when the terminal's window, or the pane, gets and loses the focus, in terminals that say so.
They only work in `on`.

### Which binding gets a key

The first of these that takes it:

1. The focused widget. A focused input therefore receives `"q"` before your `on("q")` does.
2. The `keys:` of the layouts around it, the innermost first.
3. Your bindings.
4. The defaults: Tab and Shift+Tab move focus, and so does `:alt_tab`, which is Shift+Tab on the Linux console; Ctrl+C
   quits; Ctrl+Z suspends the app until `fg`.
5. `on { |key| }`.

### Keys of the widgets

| Focused | Keys it uses |
| ------- | ------------ |
| `button` | `:enter`, `" "` |
| `vertical` with `scroll:` | `:up`, `:down`, `:page_up`, `:page_down`, `:home`, `:end`, while they can scroll it |
| `horizontal` with `scroll:` | `:left`, `:right`, `:home`, `:end`, while they can scroll it |
| `input` | Printable keys, pasted text, `:enter` with a block, and those below |

| Keys of an `input` | What they do |
| ------------------ | ------------ |
| `:left`, `:right`, `:home`, `:end`, `:ctrl_b`, `:ctrl_f`, `:ctrl_a`, `:ctrl_e` | Move the cursor |
| `:up`, `:down` | Bring back what was submitted, with `history:` |
| `:ctrl_left` and `:ctrl_right`, or with Alt, `:alt_b` and `:alt_f` | Move by a word |
| The moves with Shift | Select |
| `:backspace`, `:delete` | Delete a character |
| `:ctrl_u`, `:ctrl_k` | Delete to the start, and to the end |
| `:ctrl_w`, `:alt_backspace` or `:ctrl_backspace` | Delete the word before the cursor |
| `:ctrl_delete`, `:alt_delete` or `:alt_d` | Delete to the end of the next word |
| `:ctrl_x`, `:ctrl_c` | Cut and copy what is selected |
| `:ctrl_underscore` (also Ctrl+/), `:ctrl_y` | Undo and redo |
| `:ctrl_y` with nothing to redo | Put back the word or the part of a line that was last deleted, also in another input |

With `multiline: true` it also uses `:up` and `:down`, except on the first and the last row, `:enter`, `:alt_enter` and
`:shift_enter`. `:home`, `:end`, `:ctrl_u` and `:ctrl_k` stay on the line, and `:ctrl_home` and `:ctrl_end` go to the ends of the text.

### Pasted text

Pasted text is not read as key presses. It goes to the focused input, which inserts it without submitting, and on one line
without the line breaks at its end unless it is `multiline: true`. Otherwise it goes to `on(:paste) { |text| }`, and
without one it is dropped. It never reaches `on { |key| }`. A terminal without bracketed paste still sends pasted text as
keys.

However slowly it arrives, a paste stays in one piece. If the terminal never says where it ends, press Ctrl+C, an arrow or
Backspace, or any key after a pause of a second: that ends the paste, and keys work again.

## Kudamono::Testing

`require "kudamono/testing"` to run an app without a terminal, through the same code.

`Kudamono::Testing.start(app_class, width: 80, height: 24, inline: false, background: :dark)` starts an app and returns its
screen. Pass `inline: true` to get only the rows that an inline app takes, and `background: :light` for an app with a
`theme :light`.

| Method of the screen | Meaning |
| -------------------- | ------- |
| `press(*keys)` | Presses keys, in every form that `on` takes, such as `press("enter")`, `press("a".."c")`, `press("g g")` or `press(:blur)` |
| `type("text")` | Types a text, one key for each character |
| `paste("text")` | Pastes it |
| `click("Save")` | Clicks there, once however soon after another |
| `double_click("Save")`, `right_click("Save")`, `middle_click("Save")` | The other clicks |
| `hover("Save")` | Only moves the pointer there |
| `scroll("Save", :down)` | Turns the wheel there, `:up`, `:down`, `:left` or `:right` |
| `drag("│", [30, 2])` | Drags from one place to another |
| `advance(seconds)` | Lets time pass, for timers |
| `resize(width, height)` | Resizes the terminal |
| `deliver` | Runs the posts that are waiting, then draws; posts only run here |
| `to_s` | The text on the screen |
| `style_at("Save")` | The style there, such as `screen.style_at("Buy fruit").reverse` for a selected row |
| `state`, `app` | The state, and the app itself |
| `running?` | Whether the app has not quit |
| `copied` | The text that was last given to `copy`, or `nil` |
| `notified` | The texts given to `notify`, as an array |
| `progress` | What `progress` was last given |
| `said` | The text of all that an inline app said |

A text stands for the first place that shows it. The clicks, `hover`, `scroll` and `style_at` also take a column and a row,
counted from 0, as in `click(3, 1)` and `scroll(3, 1, :down)`. `drag` takes them as `[3, 1]`.

## Errors

| Error | Raised for |
| ----- | ---------- |
| `ArgumentError` | A word given a wrong value, an unknown option or no block |
| `NoMethodError` | A state that was not declared |
| `Kudamono::Error` | What can't work: an app without a `view`, no terminal to run in, a widget outside of the view, `after` or `say` inside it, `say` without `inline: true`, a `count:` block that doesn't add one widget, or `on(change:)` blocks that never settle |

The terminal is restored before an exception leaves `run`.
