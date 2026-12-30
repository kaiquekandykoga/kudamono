# Usage

A practical guide to Kudamono, from a first app to testing one. For every word, option and key, see the
[reference](REFERENCE.md).

- [A first app](#a-first-app)
- [Changing the state](#changing-the-state)
- [Arranging the screen](#arranging-the-screen)
- [Styling](#styling)
- [Forms](#forms)
- [Lists](#lists)
- [Panes with keys of their own](#panes-with-keys-of-their-own)
- [Dialogs](#dialogs)
- [Building your own widgets](#building-your-own-widgets)
- [Showing the keys](#showing-the-keys)
- [Timers](#timers)
- [Background work](#background-work)
- [Running other programs](#running-other-programs)
- [Inline apps and pipes](#inline-apps-and-pipes)
- [The mouse](#the-mouse)
- [Testing](#testing)
- [Examples](#examples)

## A first app

An app has a state, key bindings and a view:

```ruby
require "kudamono"

Counter = Kudamono.app do
  title "Counter"
  state count: 0

  on("+", :up) { state.count += 1 }
  on("-", :down) { state.count -= 1 }
  on("q", :esc) { quit }

  view do
    label "Count: #{state.count}", bold: true
    label "q to quit", dim: true
  end
end

Counter.run if $PROGRAM_NAME == __FILE__
```

The view is built again after every event, and only what changed is written to the terminal. So it should only describe
the screen: change the state in key blocks, timers and the like.

`Kudamono.app` returns a class, so `class Counter < Kudamono::App` with the same words works too. For a script,
`Kudamono.run do ... end` defines an app and runs it.

Helpers are plain methods, and a block may be a symbol that names one:

```ruby
Notes = Kudamono.app do
  state text: ""

  on(:ctrl_s, &:save)
  view { vertical(title: "Notes", &:editor) }

  def save = File.write("notes.txt", state.text)
  def editor = input(:text, multiline: true)
end
```

## Changing the state

`state` declares names with their defaults. Read and write them as `state.count`; a name that you didn't declare raises.
Each app instance has its own copy of the defaults. An object of your own is not copied, so make it in `initialize`:

```ruby
state player: nil

def initialize
  state.player = Player.new
end
```

To react to a change, whatever made it, use `on(change:)`. It is also how to follow what is typed in an `input`:

```ruby
on(change: :query) { |query| state.found = search(query) }
on(change: %i[name email]) { state.message = "" }
```

What counts as a change is in the [reference](REFERENCE.md#changes-to-the-state).

## Arranging the screen

The view is a `vertical` that fills the screen. Inside it, nest `vertical`, `horizontal`, `grid` and `overlay` freely:

```ruby
view do
  horizontal grow: 1, gap: 1 do
    vertical(title: "Files", width: 30) { label "README.md" }
    vertical(title: "Text", grow: 1) { label state.text }
  end
  label "q to quit", dim: true
end
```

A widget is as big as its content, unless you give it a `width:` or `height:` in cells, or a `grow:`, which shares the
space that is left by weight. Bounds go with it, as in `grow: 1, max_width: 30` for a sidebar. To push widgets apart, put
`label "", grow: 1` between them.

A `grid` aligns its children in columns, which makes tables and forms:

```ruby
grid columns: 3 do ... end                  # three equal columns
grid columns: [:auto, :grow] do ... end     # as wide as its content, then the rest
grid columns: [20, :grow], rows: [1, :grow] # sizes in cells
```

`screen.width` and `screen.height` tell the size of the terminal. The view runs again when it is resized.

## Styling

Every layout and widget takes colours and text styles:

```ruby
label "Saved", fg: :green, bold: true
label "3 errors", fg: "#ff5f5f", bg: :black
label "Buy milk", strike: true
label "recieve", underline: :curly, underline_colour: :red
vertical(title: "Files", border: :round, fg: :cyan) { ... }
```

For a text with several looks, give `label` an array. An array inside it is a text with a style of its own:

```ruby
label ["Press ", ["q", bold: true, fg: :cyan], " to quit"]
```

The colours that a command prints are drawn too, so `label "\e[32mok\e[0m"` is a green "ok". Most commands print them
only when asked to, for example with `--color=always`.

`theme` gives colours names of your own, and can choose them by the background of the terminal:

```ruby
theme accent: :cyan, muted: :bright_black
theme :light, accent: :blue

view do
  vertical(title: "Files", fg: :accent) { ... }
end
```

## Forms

An `input` edits the state that it names, and a `button` runs its block. Tab and Shift+Tab move the focus between them:

```ruby
state name: "", password: ""

view do
  grid columns: [:auto, :grow], column_gap: 1 do
    label "Name"
    input(:name, placeholder: "Ada") { focus :password }
    label "Password"
    input(:password, mask: true) { submit }
  end
  horizontal gap: 1 do
    button("Sign up") { submit }
    button("Cancel") { quit }
  end
end
```

The block of an `input` runs on Enter. With `multiline: true` it holds several lines, and Alt+Enter starts a new one if
Enter runs a block:

```ruby
input :message, multiline: true, height: 5
```

Up and Down bring back what was submitted before with `history: true`, and `suggest:` completes what is typed from a list,
shown dim until Right takes it:

```ruby
input(:command, history: true, suggest: COMMANDS) { |line| execute line }
```

With `in:`, an `input` edits another object than the state, so there can be one for each record of a list. The focus and
the cursor go with the object, also when the list is sorted:

```ruby
state.todos.each { |todo| input :title, in: todo }
```

A focused input takes the keys that you type, so `on("q")` doesn't run then. Use a key such as `:esc` or `:ctrl_s` for
what should always work.

## Lists

A list with a selection is a `vertical` of labels. `scroll_to:` keeps the selected one in sight:

```ruby
vertical scroll_to: state.selected, grow: 1 do
  state.items.each_with_index { |item, index| label item, reverse: index == state.selected }
end
```

The view runs after every event, so a list of thousands of children makes each key slow. With `count:`, the block is
called with an index, and only for the children that can be in sight. It must add one widget each time:

```ruby
vertical count: state.lines.size, scroll_to: state.line, grow: 1 do |index|
  label state.lines[index], wrap: false, reverse: index == state.line
end
```

When there is nothing to select, such as in one long text, let the user scroll with `scroll: true` and a `name:`. While it
has the focus, it takes the arrows, Page Up, Page Down, Home, End and the wheel of the mouse:

```ruby
vertical(name: :readme, scroll: true, grow: 1) { label state.text }
```

`scroll: :end` stays at the end as content is added, as a log or a chat should, until the user scrolls up. To scroll from
anywhere, for example while an input has the focus, use the method `scroll`:

```ruby
on(:page_up, :page_down) { |key| scroll :messages, key }
```

With `scrollbar: true`, a `vertical` shows where it is scrolled to. Lines that are too wide for the screen go in a
`horizontal` with `scroll: true`, which takes the left and right arrows:

```ruby
horizontal name: :wide, scroll: true, grow: 1 do
  vertical(name: :log, scroll: :end) { label state.log, wrap: false }
end
```

## Panes with keys of their own

With a `name:`, a layout can have the focus, as an input or a button can. Its `keys:` work while the focus is on it or on
anything inside it. It looks the same with the focus, so show it yourself:

```ruby
vertical name: :files, title: "Files", fg: (:cyan if focused?(:files)), scroll_to: state.file,
         keys: { up: -> { choose(state.file - 1) }, down: -> { choose(state.file + 1) }, "d" => :delete } do
  state.files.each_with_index { |file, index| label file, reverse: index == state.file }
end
```

Tab stops at each pane, and `focus(:files)` goes to one.

## Dialogs

The last child of an `overlay` is uppermost, and floats over the first, which fills it:

```ruby
view do
  overlay grow: 1 do
    vertical(title: "Todo") { ... }
    if state.confirming
      vertical title: "Delete it?", padding: 1, keys: { esc: -> { state.confirming = false } } do
        button("Yes") { delete }
        button("No") { state.confirming = false }
      end
    end
  end
end
```

The focus stays in the dialog while it is open, and goes back to where it was when it closes. The bindings made with
`on` still run.

## Building your own widgets

A helper method that uses the view words is a widget. A progress bar is two labels sharing a line by weight:

```ruby
def bar(value, colour)
  horizontal do
    label "", bg: colour, grow: value
    label "", bg: :bright_black, grow: 1 - value
  end
end
```

For what labels can't do, such as charts, `draw` gives you cells to write on. It has no size of its own, so give it one:

```ruby
draw height: 1, fg: :green do |area|
  state.loads.last(area.width).each_with_index do |load, x|
    area.write(x, 0, "▁▂▃▄▅▆▇█"[(load * 7).round], fg: (:red if load > 0.8))
  end
end
```

For a selectable list see `examples/todo.rb`, for lists that take the focus `examples/files.rb`, and for a table, which
is a grid of `:auto` columns, `examples/dashboard.rb`.

## Showing the keys

Describe keys with `help:`, and the method `help` returns those that work now. So a footer or a `?` screen can't go out
of date:

```ruby
on("q", :esc, help: "quit") { quit }

view do
  vertical name: :files, keys: { ... }, help: { %i[up down] => "move", enter: "open" } do ... end
  label help.map { |keys, text| "#{keys.first}: #{text}" }.join("  "), dim: true
end
```

Keys can also be pressed one after another, as in `on("g g")`. While a sequence waits, `help` returns only what can follow, so
the same footer shows what to press next:

```ruby
on("g g", help: "top") { scroll :log, :home }
on("g e", help: "end") { scroll :log, :end }
```

## Timers

`every` runs its block again and again, and with `if:` only while a condition holds:

```ruby
every(0.1, if: :loading) { state.frame += 1 }
```

`after` runs its block once. What it returns has `cancel`, which makes a search that waits until the typing stops:

```ruby
on(change: :query) do
  @search&.cancel
  @search = after(0.3) { state.found = search(state.query) }
end
```

## Background work

Blocks run on the app's own thread, so slow work in one stops the screen. Do it in a thread of yours, and hand the
result back with `post`:

```ruby
def follow(io)
  @reader = Thread.new do
    io.each_line(chomp: true) { |line| post { state.lines << line } }
    post { state.note = "done" }
  end
end
```

Change state only inside `post`. Then it only ever changes on one thread, and you need no locks. `run` doesn't stop your
threads or processes, so stop what you started when it returns.

`post` also works in a signal handler. To quit cleanly on `TERM`, you need the instance:

```ruby
app = Counter.new
Signal.trap("TERM") { app.post { quit } }
app.run
```

When it takes long, `progress` shows how far it is on the tab or in the taskbar, and `notify` tells a user who has gone to
another window that it is done. `on(:blur)` and `on(:focus)` say when they leave and come back:

```ruby
state away: false
on(:blur) { state.away = true }
on(:focus) { state.away = false }

def built
  progress nil
  notify "Build finished" if state.away
end
```

## Running other programs

To run another program, such as an editor, `suspend` the app. The terminal is as it was before the app while the block
runs, and then the app is drawn again:

```ruby
on("e") { suspend { system("vim", "notes.txt") } }
```

If another program has written over the screen, `redraw` repairs it:

```ruby
on(:ctrl_l) { redraw }
```

A block may also run another app, such as `on("e") { Editor.run }`. The first one waits, and is drawn again when the
other has quit.

## Inline apps and pipes

`run` fills the screen. With `inline: true` the app is drawn below the prompt instead, and takes only as many rows as it
needs. When it quits its rows are erased, and what you print next takes their place:

```ruby
app = Picker.run(inline: true)
puts app.state.picked
```

Give a long list a `height:`, or it takes the whole terminal.

`say` prints above an inline app what should stay, such as the finished steps of an installer. It takes what a `label`
does, or a block with view words:

```ruby
say "Built #{file}", fg: :green
say { horizontal(gap: 1) { label "✓", fg: :green; label file } }
```

An app also works in a pipe. Read what is piped in with `$stdin.readlines` before `run`, and print the result after it:

```sh
git branch --format="%(refname:short)" | ruby picker.rb | xargs git switch
```

## The mouse

With `run(mouse: true)`, a click focuses the input, button or layout under it, and presses the button. The wheel scrolls
what is under the pointer. While the mouse is on, most terminals select text only with Shift or Option held.

To know which child of a layout was clicked, or to drag, bind `:click` and `:drag` in its `keys:`:

```ruby
vertical(name: :files, keys: { click: ->(index) { choose(index) if index } }) { ... }
horizontal(keys: { drag: ->(x, _) { state.split = x } }) { ... } # panes that can be resized
```

`:double_click`, `:right_click` and `:middle_click` work like `:click`.

With `mouse: :hover`, `hovered?` tells what the pointer is over:

```ruby
label file, bg: (:bright_black if hovered?(:files, index))
```

## Testing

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

Time only passes with `advance`, and posts only run in `deliver`, so tests need no sleeps or threads:

```ruby
screen.app.post { quit }
screen.deliver

assert_false screen.running?
```

It can also type, paste, click, drag and look at styles: see the [reference](REFERENCE.md#kudamonotesting).

## Examples

They are in `examples/`. In a clone of the repository, run one with `ruby -Ilib examples/todo.rb`:

| Example        | Shows                                                         |
| -------------- | ------------------------------------------------------------- |
| `counter.rb`   | State, key bindings and buttons                               |
| `signup.rb`    | A form: inputs aligned by a grid, buttons, moving focus       |
| `todo.rb`      | A selectable, scrolling list made of labels, with finished items struck through |
| `search.rb`    | A list filtered as you type with `on(change:)`, and a dialog in an `overlay` |
| `dashboard.rb` | Panels, progress bars, a table and a timer                    |
| `output.rb`    | The output of a command as it arrives: `post`, `screen` and `on(:paste)`, with long lines that scroll sideways |
| `files.rb`     | Two panes with a focus and keys of their own, long lists, key sequences, the mouse, `suspend` and `copy` |
| `picker.rb`    | A fuzzy picker for pipes, drawn below the prompt: `ls \| ruby -Ilib examples/picker.rb` |
| `chart.rb`     | Charts made with `draw`, a timer that can be paused, and a `theme` |
| `chat.rb`      | Messages that scroll and stay at the end, a multiline input with a history, and `after` |
| `table.rb`     | A table to edit, with an input for each field of each record  |
| `steps.rb`     | An inline app that prints each step it has finished above itself with `say`, with `progress` and `notify` |
