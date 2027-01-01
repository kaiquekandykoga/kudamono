# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.6.1]

### Fixed

- `help` leaves out a sequence such as `"g g"` that can never start, because `"g"` or another beginning of it is bound alone.
- `help` lists the usual keys again when the focus moves to where a sequence that was begun can't go on. Before, it was empty
  until the next key.
- `help` leaves out a sequence that never runs, because a layout further in binds it too or has a longer one that begins with it.
- What `progress` shows goes away with the app. Before, it came back when the same instance was run again.
- An app with a `theme :light` or `:dark` notices when the terminal's background has changed during a `suspend`, after
  Ctrl+Z, or while another app ran inside it.
- A paste whose first bytes arrive slowly stays in one piece. Before, it could be read as keys, with Enter for its line breaks.
- `notify` shows a notification, and underlines have their styles and colours, in kitty also when `TERM` doesn't name it. The
  underlines do in Alacritty too.
- The wheel over a focused `input` with `history:` goes to the layouts and your bindings. Before, it replaced what was typed
  with what was submitted earlier.
- An `input` of one line brings back an entry of its `history:` that has line breaks with spaces in their place.
- Chinese and Japanese text no longer breaks after a currency sign or "№", nor before "￠", "℉", "′" and the like, nor before
  the "·" in a name.
- A `horizontal` with `scroll: true` shows all of a wide character that the cursor is on. Before, it could be cut off.
- It keeps the focused widget, or the cursor, in sight when the terminal gets narrower.
- The chat example brings back with Up also what was sent while the messages had the focus.
- The chat example no longer brings back blank lines, which it never sent.
- A line of Chinese or Japanese text no longer ends with "〚", "﹙" and the like, nor starts with "〛", "〞", "﹐", "﹚" and the like.
- It doesn't break between any currency sign, such as "₹" or "₿", and its amount, nor on either side of a straight quote.
- A `horizontal` with `scroll: true` takes a growing child with an endless `min_width:`, and a layout with an endless
  `padding:`. Before, both raised an error.
- The wheel over a focused `input` with no more rows to show that way leaves the selection alone.
- A double, right or middle click on the scrollbar of a list no longer runs the list's `:double_click`, `:right_click` or
  `:middle_click`.
- Two clicks with a turn of the wheel, a drag, a key or a paste between them are no double click.
- `suggest:` finds suggestions whose accents are separate characters, as in file names on macOS.
- `on`, `keys:` and `help:` raise an `ArgumentError` for what can't be a key, such as `nil`, and for a range of floats.
- A named `input` that goes on to another object has its cursor at the end also when both texts are the same.
- Undo in an `input` stops at Enter, and at where the focus was elsewhere. Before, one undo also removed what was typed earlier.

## [0.6.0]

### Added

- `input` takes `history:`, to bring back what was submitted with Up and Down, and `suggest:`, to complete what is typed.
- Ctrl+K, Ctrl+B, Ctrl+F and Alt+D work in an `input` as they do in a shell. Ctrl+Y puts back what was last deleted by a word
  or up to an end of the line, when there is nothing to redo.
- Keys pressed one after another can be bound, as in `on("g g")`, also in the `keys:` and `help:` of a layout. While one
  waits, `help` returns what can follow.
- `scrollbar: true` for a `vertical`, which the mouse can drag.
- `horizontal` takes `scroll: true`, for what is wider than the screen.
- A double click selects a word in an `input` and a triple click the line. `keys:` takes `:double_click`, `:right_click` and
  `:middle_click`.
- `notify` shows a notification or rings the bell, and `progress` shows how far some work is on the tab or in the taskbar.
- `on(:focus)` and `on(:blur)` run when the terminal's window gets and loses the focus.
- An app with a `theme :light` or `:dark` follows the terminal when that changes while the app runs.
- `strike:`, `underline:` with `:curly`, `:double`, `:dotted` and `:dashed`, and `underline_colour:`. A `label` also draws them
  in the text of a command.
- Shift+Enter and the like work inside tmux, if its `extended-keys` option is on.
- `Kudamono::Testing` has `double_click`, `right_click`, `middle_click`, `notified` and `progress`.

### Changed

- A focused `input` takes Ctrl+K, Ctrl+B, Ctrl+F and Alt+D, which went to your bindings before. So does Ctrl+Y once a text was
  deleted.
- A full-screen app shows the terminal's own cursor in the focused `input`, in the shape that the user has chosen, so that
  input methods and screen readers find it. Before, it drew one.
- The picker example matches the characters of a query wherever they are in a line, puts the best lines first and highlights
  what matched.

- The documentation has moved out of the README into a guide, `doc/USAGE.md`, and a reference, `doc/REFERENCE.md`, which
  come with the gem.

### Fixed

- On FreeBSD, Ctrl+Z no longer stops an app for good when there is no shell with job control to bring it back, as in
  `xterm -e app`. There it now does nothing but paint the screen again.
- On FreeBSD, a terminal that is closed while the app runs no longer makes writing to it raise `Errno::ENXIO`.

## [0.5.4]

### Fixed

- Dragging past the right edge of an `input` with `multiline: true` selects to the end of a wrapped row. Before, its last
  character was left out.
- A `label` and an `input` with `multiline: true` can break a line between fullwidth punctuation, such as "。" or "「", and
  Latin text. Before, the word next to it was cut in two.
- Chinese and Japanese text no longer breaks before "‼", "‥", "/", "-" and the like, nor after "«".
- A `label` with `wrap: :ellipsis` or `wrap: :middle` doesn't count the spaces at the end of a line. Before, it showed a
  "…" where only spaces were cut, and `:middle` could keep nothing but them of the end.
- The todo, search and picker examples move the selection up through the rows in sight. Before, each press scrolled the
  whole list once it had been scrolled down.
- The picker example lines up columns with tabs.
- The output example shows only the latest state of a line that is written over with an escape sequence such as `\e[1G`,
  as spinners do. Before, each state was a row of its own.
- It keeps saying how the command ended after a paste. Before, the note about the paste took its place.
- The chat example sends the draft with Enter, and deletes from it with Backspace, while the messages have the focus.
  Before, these keys did nothing.
- It takes a message that ends in "？" or "؟" for a question.
- The files example opens the editor that `VISUAL` names, and only without one that of `EDITOR`.
- The signup example goes on to the password with Enter in the name. Before, it did nothing.
- The table example reads an amount such as "1,000". Before, it counted as 0.
- It sorts names with accented letters among the others. Before, they came after "z".

## [0.5.3]

### Fixed

- The text of a focused `input` that is longer than its room stays in place while the cursor moves through it. Before, the
  cursor stayed at the right edge, and the text moved under it.
- So do the rows of an `input` with `multiline: true`. Before, the cursor stayed on the last row in sight.
- An `input` with `multiline: true` keeps the tabs of its text, and of what is pasted. Before, the first key typed turned
  them all into spaces.
- A `label` fills its lines with Chinese and Japanese text, which can break between most characters. Before, a run of it was
  moved to the next line as one word.
- An `input` with `multiline: true` wraps such text in the same way.
- The keys that move, select or delete by a word take the text of an `input` with a `mask:` as one word. Before, they showed
  where its spaces are.
- The steps example reports a step that overflows the stack. Before, it went on for ever.
- It gives the reason of a failure whose message is in UTF-16. Before, it crashed.
- It gives the reason of a failure whose message starts with a line of nothing but escape sequences. Before, it was blank.
- The output example carries a colour on to the next lines until the command resets it, as a terminal does.
- It breaks an endless line before an escape sequence, not inside it. Before, the rest of the sequence was shown as text.
- The table example no longer reads an amount such as "1_000" as 1000.
- Ctrl+O sorts it by the same field again when records are out of order. Before, it went on to the next field.
- Ctrl+D keeps the focus in the same column. Before, it went to the name.
- The files example says when it shows only the first 256 KB of a file.
- It says "nothing to list" for an empty folder. Before, the pane was blank.
- Dragging past the left or right edge of an `input` selects on beyond what is in sight. Before, not even the last
  character in sight could be selected.
- Dragging above or below an `input` with `multiline: true` selects on in the same way.
- Shift+Home and Shift+End with Ctrl or Alt select. Before, they only moved the cursor.
- So do Shift+Up and Shift+Down with Ctrl or Alt in an `input` with `multiline: true`.
- Ctrl+Home and Ctrl+End go to the start and the end of the text of an `input` with `multiline: true`. Before, they stayed
  on the line.
- Ctrl+Delete and Alt+Delete delete to the end of the next word in an `input`. Before, they deleted one character.
- Chinese and Japanese text no longer breaks before halfwidth punctuation, marks such as "ゞ" and "〜", or units such
  as "％", nor after "｢" and the like.
- An `input` with `multiline: true` can wrap at a zero width space, as a `label` does.
- `on(:shift_a)` and `on(:shift_space)` run. Before, they never did, as terminals send these as `"A"` and `" "`.
- The output example keeps a line that ends in a carriage return and a sequence that shows nothing, such as what
  `tput sgr0` prints, a window title or a bell. Before, it was blank.
- The files example says when it shows only the start of a file in `/proc`, whose size is given as 0.
- It takes a file for binary wherever its zero byte is in what is read. Before, only the first 1024 bytes counted.
- It says that it cannot edit a folder. Before, "e" did nothing.
- The table example rounds half a cent up. Before, 1.5 at 0.35 came to 0.52.
- The steps example names the class of an error without a message. Before, the reason was blank.
- The chat example goes on in the draft when you type or paste while the messages have the focus. Before, that was lost.

## [0.5.2]

### Fixed

- `focus` on the widget that already has it brings it back into sight in a `vertical` with `scroll:`. Before, nothing
  happened when it had been scrolled away.
- `help` has the keys that go on to your bindings from the first and the last row of an `input` with `multiline: true`.
  Before, `:up` and `:down` were left out there, though they worked.
- `on(:ctrl_6)` and the like, from Ctrl+2 to Ctrl+8, and `on("ctrl_~")` run. Before, they never did, as terminals send
  these as other keys, such as `:ctrl_caret`.
- `rows: false` on a `grid` means none, as `nil` does. Before, it raised an error.
- The todo example scrolls to the item that you add, and selects it.
- The output example shows a line that ends in a carriage return and a colour reset, or a sequence that shows the cursor.
  Before, it was blank.
- The picker example keeps its count in sight on a low terminal.
- It prints the line that you pick with its own bytes, also when it is not valid UTF-8, such as some file names. Before,
  it had a "�" in it, and named no file.
- The steps example exits with status 1 when it is stopped before the end. Before, it was 0, as if all was done.
- It says "stopped" with Ctrl+C too.
- It reports a step that fails with a `ScriptError`, such as `NotImplementedError`. Before, it went on for ever.
- It gives the reason of a failure whose message starts with an empty line.
- The table example reads "7." as 7 on Ruby before 3.4, too. Before, the total dropped while you typed "7.5".
- It no longer reads an amount such as "0x10" as 16.
- It keeps its header to one row on a narrow terminal. Before, it wrapped and pushed the records out of sight.
- The dashboard example keeps each service to one row on a narrow terminal.

## [0.5.1]

### Fixed

- What is undone or typed over in an `input` with a `name:` stays in the object that it was done in. Before, when the
  input went on to another object with an equal text, undoing brought the text of the first one into it, and typing
  replaced all that had been selected.
- The cursor of an `input` inside a `vertical` with `scroll:` stays in sight as you type. Before, a multiline one
  grew past the bottom, and the text was typed out of sight.
- `suspend(&:edit)` calls that method of the app. Before, it raised an error.
- `name: false` on an `input` means none. Before, all inputs with it were one, and typing always went to the first.
- `vertical(scroll: true, name: false)` raises the error about the missing name.
- A `name:` that is not valid text, such as that of some files, works. Before, it raised an error.
- `after` and `say` raise an error in the block of a `draw`, as anywhere in the view. Before, every paint added one more.
- An `:auto` row or column of a `grid` whose cells are all hidden leaves no gap. Before, there were two in its place.
- The kitty keyboard protocol is turned on in Rio and Alacritty also when their terminfo is not installed.
- foot and Rio get `"#rrggbb"` colours as they are over SSH, too. Before, they became the nearest of the 256.
- The files example doesn't crash when a file whose name is not valid UTF-8 is opened.
- It keeps a line with a form feed or a carriage return to one row.
- It no longer shows a "�" at the end of a long file that it cuts.
- The table example keeps its total to one row. Before, a huge one pushed the records out of sight.
- It says what its records are sorted by only while they are. Before, it still did after one was added or changed.
- Ctrl+C and Ctrl+\ in a program that was started in `suspend` go to that program only. Before, they also ended the app.
- With `run(mouse: true)`, `hovered?` is false, as the terminal doesn't report where the pointer is. Before, it stayed true
  for what had been clicked last.
- Page Up and Page Down held down in a long list with `count:` and `scroll:` move by the pages of the list. Before, they
  could move by those of the screen, far past where they should.
- Such a list counts its `gap:` when it is scrolled a long way, or by several keys at once.
- A click in an `input` that is higher than the `vertical` with `scroll:` around it leaves the text in place. Before, the
  list jumped to the start of the text, and the cursor could be out of sight.
- What you `say` between two runs of an app comes out when the next one starts. Before, it was lost.
- What you `say` before a run has the colours of the `theme :light` on a light background. Before, it had those of the
  `theme :dark`.
- Ctrl+Tab and Ctrl+Shift+Tab work in mintty. Before, they were lost.
- The `placeholder:` of an `input` with `multiline: true` that has several rows, by its `height:` or `grow:`, wraps and
  keeps its line breaks. Before, it was cut to one row.
- `nil` and `false` in place of the styles in a `label` with several looks, as in `["text", nil]`, mean none. Before,
  they raised an error.
- `focus(false)`, `focused?(false)` and `hovered?(false)` are the same as with `nil`.
- `on` with a range that has no beginning raises an error that says so.
- The chat example shows the message that you send, also after you have scrolled up.
- The files example lists the folder again after the editor.
- The picker example matches only what is seen of a line, and not the hidden address of a link.
- The picker and files examples keep a line to one row also when an escape sequence in it moves the cursor down.
- The focused widget of a `vertical` with `scroll:` stays in sight when the list around it is sorted or gets rows above.
  Before, it was pushed out of sight, and you typed into what you couldn't see.
- When the focused row of a `vertical` with `count:` and a `name:` is scrolled far out of sight, the list takes the focus.
  Before, it went to the first widget of the view, and the keys no longer reached the list.
- Tab goes to the first row of a `vertical` with `count:` and `scroll:`, and Shift+Tab to the last one, as without
  `count:`. Before, they went to a row somewhere near what was in sight.
- Typing in an `input` beside a very long text, in the same child of a `vertical` with `scroll:`, is no longer slow, and a
  child with a huge `height:` no longer takes up all the memory.
- After a click in an `input` that is scrolled, the text stays in place as you type and move in what is shown. Before, it
  jumped at the next key, even at one that the input doesn't use.
- An `input` with `multiline: true` and several rows is as wide as the longest line of its `placeholder:`. Before, it was
  as wide as all of them together.
- `on("alt_ ")` is the same as `on(:alt_space)`. Before, its block never ran.
- Ctrl+? is Backspace also in the terminals that send keys as numbers. Before, it was lost there.
- The output example shows a line that isn't finished, such as a question. Before, it only came with its line break.
- It shows the latest state of a progress line that is written over again and again. Before, it could show the oldest.
- The files example opens the folder of a file that it is started with, and says when it can't open what it is given.
  Before, it showed an empty folder.
- Going up from a hidden folder selects that folder.
- It lines up the columns of a file with tabs.
- The table example keeps the order of records that are equal in what they are sorted by. Before, they were shuffled.
- Its total is never "-0.00".
- The signup example takes "Name and password are required" away once you type. Before, it stayed until the next submit.
- Ctrl with a letter works on a keyboard layout without Latin letters, such as a Cyrillic one, in the terminals with the
  kitty keyboard protocol. Before, it was lost there, and Ctrl+C could not quit.
- `on("ctrl_/")` is the same as `on(:ctrl_underscore)`, and so on for Ctrl with `_`, `\`, `]`, `^`, `@`, `[` and `?`, also
  with Alt. Before, their blocks never ran.
- An inline app that is ended in the middle of a paint leaves the terminal wrapping long lines. Before, the shell wrote
  over the end of its line.
- Tab and Shift+Tab go on from the focused row of a `vertical` with `count:` and `scroll:` also after it was scrolled out
  of sight. Before, they could do nothing.
- Typing into an `input` of such a list that was scrolled out of sight brings it back. Before, the first character
  arrived, and then the list took the focus.
- The cursor of a high `input` inside a `vertical` with `scroll:` is in sight also when Tab and the text come at once.
- The focused widget of a `vertical` with `scroll:` stays in sight when the terminal gets smaller, and when what is above
  it gets higher. Before, it was pushed out of sight.
- Such a list stays where it was scrolled to when a dialog over it closes. Before, it jumped to the focused widget.
- A click or a drag in an `input` that is partly out of sight in such a list leaves the text in place. Before, the list
  moved under the pointer, and other text was selected.
- `focus` on a widget that is hidden leaves the focus as it was, or where the same block had put it before. Before, the
  first widget of the view could get it.
- `focused?` is right at once when a block asks for a widget and then for one that isn't in the view. Before, it was
  wrong until the next event.
- The files example opens a file whose name starts with "~". Before, it crashed.
- It says when it can't open a folder that you go to.
- Its messages can be read on a narrow terminal. Before, the keys beside them left no room.
- The output example lines up columns with tabs.
- The steps example says which step failed and ends. Before, it went on for ever.

## [0.5.0]

### Added

- `input :title, in: todo` edits a value of a hash, an item of an array or an attribute of any
  object, not only the state. Every `input` takes a `name:` for `focus`.
- An `input` undoes with Ctrl+/ (`:ctrl_underscore`) and redoes with Ctrl+Y. Text is selected with
  Shift and the moving keys or by dragging, and copied and cut with Ctrl+C and Ctrl+X.
- `vertical(name: :log, scroll: true)` is scrolled by the user, row by row, and `scroll: :end` also stays at the
  end as content is added. `scroll(:log, :page_up)` scrolls it from anywhere.
- `say` prints above an inline app, into the scrollback of the terminal.
- `label` cuts long lines with a "…" with `wrap: :ellipsis` or `wrap: :middle`.
- `label` takes an array of texts with styles of their own: `label ["Press ", ["q", bold: true]]`.
- `help:` describes keys, for `on` and for layouts, and `help` returns those that work now.
- `theme` names colours, also apart for light and dark terminals.
- `min_width:`, `max_width:`, `min_height:` and `max_height:` for every widget.
- `every(seconds, if: condition)` runs only while the condition holds, and `after(seconds) { }` runs
  once and can be cancelled.
- `keys:` of a layout take `:drag`, and `run(mouse: :hover)` with `hovered?` tells what the pointer is over.
- The kitty keyboard protocol is turned on in terminals known to support it, so that keys such as `:shift_enter`
  arrive.
- `draw { |area| }`, a widget to write cells on, for charts.
- `Kudamono::Testing` has `drag`, `hover`, `said` and `start(background: :light)`.
- The examples `chart.rb`, `chat.rb`, `table.rb` and `steps.rb`.

### Changed

- `label` with an array shows its items joined, no longer the array as `to_s` writes it.
- With something selected in an `input`, Ctrl+C copies it instead of quitting. The next one quits.
- An `input` takes the moving keys with Shift, which select. Before, they counted as the ones without it, so that
  Shift+Up on the first row of a multiline one went on to `on(:up)`.
- `mouse:` of `run` only takes `true`, `false` and `:hover`.
- `wrap:` of a `label` no longer takes other symbols and strings as `true`.

### Fixed

- `help` is right from the first paint, and as soon as a list with `scroll:` can or can't be scrolled any more. Before,
  it was so only after the next event.
- `hovered?` follows what moves under a pointer that stays, such as the rows of a list that the wheel scrolls.
- `scroll` works before `run`, and in the event that brings the list into the view. Before, it was ignored.
- A child with a size or a minimum of its own keeps it in an `:auto` column or row of a `grid` when space is short.
  Before, it could be squeezed out of sight.
- `help: false` means none. Before, the key was listed with the text "false".
- `width: false` and `height: false` mean none for a hidden widget, too. Before, they raised an error.
- So do `min_width: false` and the other bounds next to one that is set.
- `copy` reads text in the C locale as UTF-8. Before, its letters were replaced.
- `copy` takes text in encodings that Ruby can't convert. Before, it raised an error.
- `link:` reads text in the C locale as UTF-8, too.
- So does `on`, which also takes keys in encodings that Ruby can't convert.
- `Kudamono::Testing` finds text in the C locale, and types text in encodings that Ruby can't convert.
- The chat example doesn't send a message made of Unicode spaces.
- The files example keeps both panes in sight when the terminal gets narrower than where they were divided.
- The total of the table example is never "Inf" or "NaN".
- The steps example ends when there are no steps.
- The picker example keeps each line to one row.

## [0.4.0]

### Added

- Layouts take `name:`, with which they can have the focus, and `keys:`, bindings that work
  while the focus is on the layout or inside it. A `vertical` with a name also remembers
  where it is scrolled to.
- `vertical(count: 10_000) { |index| }` for long lists: only the children that can be in sight
  are made.
- `run(inline: true)` draws the app below the prompt instead of filling the screen.
- Apps work in pipes, such as `ls | ruby picker.rb` or `choice=$(ruby picker.rb)`.
- `run(mouse: true)`: clicks focus and press, the wheel is `:up` and `:down`, and the
  `keys:` of a layout take `:click`.
- `input` takes `multiline: true`.
- An `input` moves by words with Ctrl or Alt and the arrows, or with Alt+B and Alt+F, and
  Alt+Backspace deletes a word.
- Special keys with modifiers, such as `:shift_up` and `:ctrl_left`.
- `suspend { }` gives the terminal back while the block runs, and Ctrl+Z suspends the app
  until `fg`.
- `copy(text)` puts text on the clipboard, and `link:` makes a widget a link.
- `Kudamono::Testing` has `style_at`, `click`, `scroll`, `copied` and `start(inline: true)`.
- The examples `files.rb` and `picker.rb`.

### Changed

- `on { |key| }` gets special keys with their modifiers, such as `:shift_up` where it got
  `:up`. A binding for the plain key still runs for those that have none of their own.
- `on { |key| }` no longer gets `:ctrl_z`; bind it with `on(:ctrl_z)`.
- `"#rrggbb"` colours become the nearest of the 256 in terminals that don't say that they
  have more, and `NO_COLOR` turns colours off.
- Each paint is written as one synchronized update, which avoids flicker.

### Fixed

- A child of a `vertical` or a `horizontal` that is hidden with a size of 0 leaves no gap.
  Before, there were two gaps in its place.
- Alt+Ctrl+[ is `:alt_esc` in terminals that send it as `ESC [ 91 ; 7 u` or
  `ESC [ 27 ; 7 ; 91 ~`. Before, it lost its Alt.
- Alt with a character of several code points is one key. Before, its accent was typed.
- `on` takes characters that Unicode normalization replaces, such as `on("\u0958")` of the
  Devanagari script or `on("\u2126")`. Before, their blocks never ran.
- Sequences that programs in tmux pass on to the terminal outside are removed from text whole.
- `advance` in `Kudamono::Testing` raises an error for what is no finite number. Before,
  `Float::NAN` stopped the timers and `Float::INFINITY` hung.
- The last line of the dashboard example and the help of the counter example keep to one row on
  narrow terminals.

## [0.3.2]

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
- `on(:f1..:f12)` binds F10 to F12 too, and ranges such as `:f9..:f12` work. Before, they bound
  nothing or only up to F9.
- `on(:ctrl_A)` is `on(:ctrl_a)`. Before, its block never ran.
- `on` takes emoji made of several code points, such as `on("👍🏽")`. Before, their blocks
  never ran, and such an emoji was typed as several keys.
- A letter typed with a separate combining accent is one key, as in `on("é")`.
- Typing a flag or a joined emoji just before another emoji in an `input` no longer garbles
  both.
- `on` without keys and without a block in a subclass drops the inherited catch-all.
- Long text from an input method, in the keyboard protocol of kitty, is no longer lost.
- A paste ends in terminals that send 8-bit control characters. Before, it went on for ever.
- Late replies from such terminals are no longer typed.
- Alt+Enter on a keypad in application mode is `:alt_enter`, also when sent as `ESC O 3 M`.
- Shift+Home, Shift+End and Ctrl+End in the st terminal.
- Shift and Ctrl with Insert and Delete there. Ctrl+Delete also lost the next keys.
- Shift+Tab moves the focus back on the Linux console, which sends it as Alt+Tab.
- `state[nil]` raises the error about an undeclared state.
- `Kudamono::Testing` presses keys by their names as strings, such as `press("enter")`.
- It also presses arrays, ranges and sets of keys, and letters with a separate accent.
- A child of a `vertical` hidden with `width: 0` adds no height, and neither does one of an
  `overlay`.
- A child of a `horizontal` hidden with `height: 0` adds no width.
- Growing children hidden in these ways take no share of the space.
- Inputs and buttons hidden with `width: 0` or `height: 0`, or inside of what is, don't take the
  focus.
- Neither does a hidden layer of an `overlay` keep it from the ones below.
- An underlined `input` or `button` with a background no longer underlines the empty space.
- `button` refuses `key:` and `on_press:`, and `input` refuses `state:`, `memory:` and
  `on_enter:`, as any unknown option. Before, they broke the widget.
- An app whose terminal window was closed ends quietly on macOS, too, both while it reads the
  size and when it leaves raw mode.
- An error in an app whose terminal has gone is no longer hidden by one from leaving raw mode.
- `redraw` works after a program that has left the terminal in line mode, such as `stty sane`.
- `redraw` sets the terminal title again.
- On terminals without an alternate screen, such as the Linux console, the shell's prompt comes
  back at the bottom, not in the middle of what the app drew.
- Text erased with a backspace and `ESC [ K`, as shells do, is gone. So `ls -x` becomes `ls -l`.
- So is text erased with `ESC [ J` or `ESC [ X`.
- So is text of three characters or more that is erased by printing spaces over it.
- Coloured text prints over what is before its backspaces, as coloured percentages and spinners
  do.
- A line cleared with spaces between two carriage returns leaves no empty line.
- Text after `ESC [ 60 G` or `ESC [ 60 C` stays on its line after a carriage return, as in the
  `[ OK ]` of boot messages.
- Moving back past the start of the line, as with `ESC [ 1000 D`, starts a new line. Before,
  the texts were joined.
- So does moving back to the start of a coloured text.
- So do moving up with `ESC [ A` and `ESC [ F`, and down with `ESC [ e` and U+0084.
- Moving along the line with `ESC [ a`, ``ESC [ ` `` and `ESC [ I` leaves spaces.
- The window titles that prompts set in tmux and screen are removed.
- Lines drawn with the control characters SO and SI, as most programs do, are lines.
- `ESC c` and `ESC [ ! p` reset the colours of a `label`, and `ESC 8` and `ESC [ u` restore
  the saved ones.
- A skin tone after something that is no emoji takes its own two columns.
- U+1171E, a sign of the Ahom script, takes a column on older Rubies, too.
- The help lines of the search, todo and signup examples keep to one row on narrow terminals.
- So do the percentages of the dashboard example.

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
