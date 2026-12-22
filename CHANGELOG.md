# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed

- Wrapping no longer joins two words when the spaces between them don't fit on the line.
- A `vertical` measures a child whose `width:` is larger than the space at the width it
  is drawn with, so its last lines are not cut off.
- Children of a `horizontal`, and the columns of a `grid`, are limited to the space that
  is left. Before, long text ran past the edge instead of wrapping, and right borders
  and text aligned to the right could be out of sight.
- A button with `reverse: true` shows that it has the focus, and an `input` with
  `reverse: true` shows its cursor.
- DCS, SOS, PM and APC sequences in text are removed whole, and so are those of two
  characters, such as `ESC 7`. Before, all but the `ESC` was left on the screen.
- The view no longer runs again after a timer has quit.
- A `Set` as the default of a state is copied for each app instance, and `on(change:)`
  notices when it is changed in place.
- A negative `width:` or `height:` counts as 0, and no longer moves the widgets after it.
- The cursor of an `input` can be seen on characters without a width.
- An empty `title:` no longer leaves a hole in the border.
- An `input` with an empty `mask:` hides its text with the default character. Before, it
  showed it.
- Alt with an arrow or another special key is no longer read as Escape and that key in
  terminals that send an extra `ESC`, such as iTerm2.
- Keys with modifiers sent as `ESC O 2 P`, such as Shift+F1 in Konsole, no longer type
  text.
- Shift, Ctrl and Alt with arrows and editing keys in rxvt, and Alt+F1 to Alt+F5 on the
  Linux console. Before, some did nothing, and Shift+Delete also lost the next key.
- Shift+Enter and other modified Enter, Tab, Escape, Backspace and Space keys in terminals
  that send them as `ESC [ 27 ; 2 ; 13 ~` or `ESC [ 13 ; 2 u`, such as Ghostty and kitty.
- The numeric keypad in application mode.
- A terminal's late reply to another program, and the end of a very long sequence, are no
  longer typed into the app.
- The 8-bit forms of escape sequences are removed from text whole.
- The Unicode line and paragraph separators start a new line. Before, they were deleted,
  which joined the lines.
- Hexagrams, trigrams, Tai Xuan Jing symbols, counting rods and the newer Tangut
  characters take two columns, and Arabic, Syriac and Kaithi number signs take one.
- After an app has ended, programs that read from the same terminal no longer fail with
  "Resource temporarily unavailable".
- An app whose terminal has gone ends quietly also when it was about to draw.
- A `horizontal` with growing children asks for enough width to show them whole, for
  example in a dialog.
- The children of a `vertical` and the rows of a `grid` are limited to the space that is
  left, so a nested `scroll_to:` works without `grow:`, and boxes keep their bottom border.
- `grow: nil` means 0, sizes that aren't whole are rounded down, and `fg: false` and
  `bg: false` mean no colour. Before, they raised errors or drew a broken box.
- A key that changes nothing in an `input` leaves the state alone. Before, Delete could turn
  `nil` into `""` and run `on(change:)`.
- The view no longer runs again after an `on(change:)` block has quit.
- An app can be run again after it has quit. Before, `run` returned at once.
- `every` without a block raises an error at once, not when the timer fires.
- `focused?(nil)` says whether nothing has the focus, instead of raising an error.
- Blocks may be given as symbols, such as `post(&:quit)` or `button("Quit", &:quit)`, which
  call that method of the app. Before, they raised an error.
- `on` takes arrays of keys. Before, their blocks never ran.
- `focus` with a name that isn't in the view leaves the focus where it is. Before, it moved
  to the first widget.
- A `Struct` as the default of a state is copied for each app instance, and `on(change:)`
  notices when it is changed in place.
- State may contain itself, such as a tree whose nodes link to their parents.
- `focus` with a name that isn't in the view leaves an app without focus as it is, too.
- Focus returns to where it was when a dialog closes, also if `focus` was called in the
  event that opened it.
- Buttons with symbol or method blocks keep the focus when one before them leaves the view.
- Layouts take symbol blocks, such as `vertical(&:sidebar)`. Before, they raised an error.
- Lambdas and methods given as blocks may take fewer arguments than they are passed.
- Symbol blocks can call private methods of the app, and pass on the arguments that the
  method requires, as in `input(:draft, &:add)` with `def add(value)`.
- The view no longer runs again after it has called `quit` itself.
- The `name:` of a button may be a number, and so may what `focus` and `focused?` take.
- `on` takes ranges and sets of keys. Before, their blocks never ran.
- Posts made after the terminal has gone are dropped, instead of piling up.
- State may be called `raise`, `check!` or `define_singleton_method`.
- A `Data` as the default of a state is copied for each app instance, and `on(change:)`
  notices when something inside it is changed in place.
- A state keeps the class of a default that is a kind of `Array`.
- The elements of a set, and the keys and the default value of a hash, are copied for each
  app instance, too.
- Changing an element of a set or a key of a hash in place runs `on(change:)` once. Before,
  it raised "keeps changing state".
- `title: false` and `placeholder: false` mean none, and `gap:`, `padding:`, `align:`,
  `valign:` and a grid's `rows:` may be `nil`, which means their default.
- A title too narrow to show no longer leaves a hole in the border.
- `gap:` and `padding:` are rounded down to whole cells, and negative ones count as 0.
  Before, spacing was uneven, and children were drawn over each other or the border.
- `grow: Float::INFINITY` takes all the space left, and `grow:` may be a `BigDecimal`.
- A `width:` or `height:` that is not a number, such as `0 / 0.0`, counts as 0.
- An endless `height:` inside a `vertical` with `scroll_to:` no longer freezes the app, and an
  endless `width:` inside a growing child no longer raises an error.
- A `vertical` with growing children asks for enough height to show them whole, for example
  in a dialog.
- A fractional `scroll_to:` is rounded down.
- Output of commands in the C locale, and text in encodings that Ruby can't convert, are
  read as UTF-8. Before, letters were replaced, or an error was raised.
- Vertical tabs, form feeds and U+0085 start a new line. Before, they joined the lines.
- Text that `man` prints in bold or underlined is no longer doubled.
- The 8-bit form of colour sequences colours a `label`, too.
- A `label` keeps coloured spaces at the end of its text, such as a bar made of them.
- Text wraps at all Unicode spaces that allow it, and at zero width spaces.
- Hangul Jamo Extended-B characters take no column, U+3248 to U+324F take one, and on older
  Rubies the newest emoji take two.
- Wrapping long text without spaces on a wide line is no longer slow.
- Reversed text in a `label` with `reverse: true` can be told from the rest.
- A late cursor position report is no longer read as F3, and mouse reports that another
  program has left on no longer type text.
- The end of a very long sequence that arrives in two pieces is no longer typed.
- Alt+[ is no longer lost when another key follows at once.
- Delete and Insert in the st terminal, and Tab on a keypad in application mode.
- `Kudamono::Testing` types and pastes text in other encodings.
- The todo example says "1 item", and the output example "1 character". The output example
  keeps the newest line in sight when a line holds line breaks.
- Ctrl+C and Ctrl with other letters in terminals that send them as `ESC [ 99 ; 5 u` or
  `ESC [ 27 ; 5 ; 99 ~`, such as kitty and Ghostty, also with Shift. Before, they did nothing.
- In the same forms, Ctrl with `[`, `\`, `]`, `^`, `_`, `/` and `@`.
- In the same forms, Ctrl+Space is `:ctrl_space`. Before, it typed a space.
- In the same forms, Alt with a character.
- In the same forms, plain and shifted characters.
- The numeric keypad in the keyboard protocol of kitty.
- Keys that terminals report with an event type or alternate codes, such as repeats.
- A terminal's late reply about colours that arrives in two pieces is no longer typed.
- Neither are such replies about its capabilities and graphics.
- Pasting a line with its line break into an `input` no longer adds a space at the end.
- A carriage return within a line, as in the output of progress bars, starts a new line.
  Before, it was deleted, which joined the texts.
- Underlined text whose underscore is printed second no longer turns into underscores.
- Bold letters with combining accents are no longer doubled.
- Neither are bold wide characters with one backspace for each column.
- On older Rubies, the newest combining characters take no column.
- A colour string changed in place is drawn.
- An emoji that a terminal draws one column wide, such as a keycap, no longer leaves the
  character that was behind its second column.
- What follows a joined emoji, such as a family, is drawn again in terminals that draw its
  parts side by side.
- A fixed `width:` in a `horizontal` is kept when a long widget comes before it. Before, the
  fixed one could be squeezed out of sight.
- So is a fixed `height:` in a `vertical` without `scroll_to:`.
- So is a fixed column of a `grid`.
- So is a fixed row of a `grid`.
- `wrap: nil` means the default. Before, it turned wrapping off.
- An endless `gap:` around a single child no longer raises an error.
- A `scroll_to:` that is not a number, such as `0 / 0.0`, counts as 0.
- A `width:` or `height:` of the wrong type, such as `"10"`, raises an error that names it.
- So does a `grow:`, which failed only when it was drawn.
- So do `gap:`, `padding:`, `column_gap:` and `row_gap:`.
- So does a `scroll_to:`.
- A `label` with very many lines no longer slows down every key: only the lines in sight are
  drawn, and they are wrapped once.
- A `Struct` in the state may have members called `members` or `dup`.
- A `Data` in the state may have members called `class` or `instance_variables`.
- `on` takes numbers, such as `on(1..9)`. Before, their blocks never ran.
- `on` takes characters as symbols and names as strings, such as `on(:q)` and `on("enter")`.
  Before, their blocks never ran.
- `on` takes control characters, such as `on("\n")`. Before, their blocks never ran.
- An app can use a class of its own called `Timer`.
- An app class may have class methods called `timers`, `bindings`, `watchers`, `defaults` or
  `catch_all`.
- `every(nil)` and `every("1")` raise the error about a positive interval.
- `focus` called in the view no longer leaves one widget drawn with the focus while
  `focused?` says that another has it.
- After `focus(nil)`, closing a dialog that was entered with Tab leaves nothing focused again.
- An app that runs another app from a block is drawn right when that one has quit.
- A terminal that reports only its width or only its height falls back for the other alone.
- The output example keeps the newest 1,000 lines, so its memory doesn't grow without limit.
- The todo example doesn't add an item made of Unicode spaces.
- The signup example doesn't accept Unicode spaces as a name or a password.
- The search example ignores spaces around the query.
- The gem has a homepage and links to its source and changelog.
- The README lists `:ctrl_backslash`, `:ctrl_right_bracket`, `:ctrl_caret` and
  `:ctrl_underscore`.
- In the forms of kitty and `modifyOtherKeys`, Ctrl with 2 to 8 and with `~` are the keys
  that other terminals send, such as `:ctrl_space` for Ctrl+2.
- Ctrl+Shift+minus is `:ctrl_underscore` there too.
- The text that kitty reports along with a key is what gets typed.
- Text from an input method that arrives without a key is typed. Before, it was lost.
- Alt with a key of a keypad in application mode, such as `:alt_0`.
- Ctrl with a letter on a keyboard layout that isn't Latin, such as a Cyrillic one.
- Keys from terminals that send 8-bit control characters are no longer typed as text.
- A key sequence that never ends no longer takes ever more time and memory.
- Text that moves the cursor to the start of the line, as progress bars do with `ESC [ G`,
  starts a new line, as with a carriage return. Before, the texts were joined.
- So does text that goes back to a saved cursor position.
- Moving to the next line with `ESC E` or `ESC [ E` breaks the line.
- So does moving down with `ESC D` or `ESC [ B`.
- Moving forward with `ESC [ C` leaves spaces, as in the output of system information tools.
- Moving to a column with `ESC [ 20 G` fills up to it with spaces.
- Moving back with `ESC [ D` prints over what is there, as backspaces do.
- A character repeated with `ESC [ b` is repeated.
- Lines drawn with the terminal's line drawing letters are lines. Before, they were letters
  such as `lqqk`.
- Several backspaces in a row print over what is before them, so `10%` becomes `11%`.
- A backspace, a space and a backspace erase a character.
- Joined consonants of Indian scripts, such as Devanagari, take the columns that terminals
  give them.
- An underlined `label` with a background no longer underlines the empty space after its
  text.
- The background of an outer layout stays behind the upper layers of an `overlay`.
- Pasting a line that ends in a Unicode line break, or in an escape sequence after its line
  break, no longer adds a space at the end.
- An endless `gap:` in a layout with `scroll_to:` no longer raises an error.
- Neither does an endless `padding:` on an `overlay`.
- A `title:` made only of spaces leaves the border whole.
- A title that is cut short no longer ends in spaces.
- Fixed sizes are kept when the gaps around children without room take the rest.
- A colour string in another encoding works, and an invalid one raises the usual error.
- Emoji and symbols that some terminals draw one column wide, such as single flag letters,
  leave nothing behind in their second column.
- A child of a `horizontal` that is left without any width no longer adds height.
- Neither does one in a cell of a `grid`.
- A child with `height: 0` no longer adds width.
- A very long text in an `input` no longer slows down drawing.
- An `input` edits the text that the state has at that moment. Before, a key that came
  after a change of the state in the same event could bring the old text back.
- `on` takes keys in other encodings.
- `on` takes accented characters written with a separate combining accent.
- `on(:ctrl_i)`, `on(:ctrl_j)`, `on(:ctrl_m)` and `on(:ctrl_h)` are `:tab`, `:enter`,
  `:enter` and `:backspace`, also with Alt. Before, their blocks never ran.
- `on(:space)` is `on(" ")`. Before, its block never ran.
- `on` with an endless range raises an error. Before, it hung.
- `on` takes any `Enumerable` of keys.
- `on(change: false)` is the same as leaving `change:` out. Before, it raised an error.
- `on(change:)` takes nested arrays and sets of names.
- `on(change:)` with something that can't be a name raises an error that says so.
- So does `input` with something that can't be a name, such as `nil`.
- A state declared both as a string and as a symbol is one state, and the last default wins.
- An app may have instance variables called `@title`, `@view`, `@timers` and so on.
- `focus` on a name that the view lacks no longer undoes a `focus` just before it.
- After `focus(nil)` in a dialog, closing it gives the focus back to what had it before.
- `redraw` sets the terminal up again, so an app works after an editor that it has run.
- The terminal title of an app is back when an app that it has run has quit.
- An app no longer crashes when Ruby's output has another encoding than UTF-8.
- `on(change:)` notices a default of a hash that was changed in place.
- `on(change:)` runs at once when the view changes the state. Before, it waited for the
  next event.
- Posts to an app whose terminal could not be opened no longer pile up.
- `Kudamono::Testing` presses keys in every form that `on` takes.
- `deliver` in `Kudamono::Testing` always shows the current state.
- `advance` in `Kudamono::Testing` raises an error for a negative time.
- `type` and `paste` in `Kudamono::Testing` take numbers and symbols.
- The search example ignores Unicode spaces around the query.
- The output example counts an emoji as one character.
- The todo example leaves out the spaces around a new item.
- The signup example greets without the spaces around the name.
- The README says which defaults of the state are copied for each app, and which are shared.
- The README lists `:alt_tab` and `:alt_ctrl_x`.

## [0.3.1]

### Fixed

- The cursor of an `input` is at the end of its text when the input comes back into
  the view, and moves there when the app changes the text. Before, it stayed at its
  old position, so typing could insert in the middle of the new text.

## [0.3.0]

### Added

- Ctrl+W in an `input` deletes the word before the cursor. Words are separated by
  whitespace. An app's own `on(:ctrl_w)` no longer runs while an input has the focus.

## [0.2.0]

### Added

- `overlay`, a layout that draws its children on top of each other, for dialogs and
  notices. Focus stays in the uppermost child that can have it, and returns to where
  it was when that child goes away.
- `on(change: :name) { |value, before| }`, which runs after the state called `name`
  has changed, also when it was changed in place.
- `examples/search.rb`, a list filtered as you type, with a dialog.

## [0.1.0]

### Added

- App DSL: `title`, `state`, `on`, `every` and `view`.
- Layouts: `vertical`, `horizontal` and `grid`, with gaps, borders, titles and
  padding; `vertical` can scroll to a child.
- Widgets: `label`, `input` and `button`.
- Focus handling, key parsing, Unicode column widths and differential rendering.
- `Kudamono::Testing`, a headless driver for app tests.
- `screen`, with the `width` and `height` of the terminal in cells.
- `redraw`, to paint every cell again when something else wrote over the screen.
- `post { }`, to run a block on the app's thread from another thread or a signal
  handler, and draw again.
- `app` and `deliver` on the testing screen, to test posts without threads.
- `on(:paste) { |text| }`, for pasted text that no input took, and `paste` on the
  testing screen.
- `examples/output.rb`, which shows the output of a command as it arrives.

### Changed

- The view runs again when the terminal is resized, and first runs once the
  size is known: when `run` has opened the terminal.
- A line feed is now `:enter`, so Ctrl+J can no longer be bound separately from
  Enter.
- Drawing is several times faster, with the same output.
- `label` draws the colours and attributes that its text asks for with escape
  sequences, such as the coloured output of a command. All other sequences, and those
  in other widgets, are removed whole. Before, only the `ESC` byte was, which left text
  such as `[32m` on the screen.
- Pasted text is inserted into the focused input as one edit, and is no longer
  read as key presses.

### Fixed

- F1 to F5 on the Linux console.
- An arrow key whose bytes arrive in pieces is no longer read as Escape when a
  timer fires in between.
