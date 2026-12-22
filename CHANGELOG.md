# Changelog

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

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
