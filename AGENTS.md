# Kudamono

A compact TUI framework for Ruby, exposed as a DSL. This file is the source of
truth for agents; `CLAUDE.md` is a symlink to it, so edit only `AGENTS.md`.

## Workflow

1. **The main agent plans.** It explores, decides the design, and writes a brief:
   the behaviour wanted, public API, edge cases, and files involved.
   It does not write Ruby code itself.
2. **It hands off to the matching sub-agent** (table below), passing the whole
   brief. Sub-agents start with no knowledge of the conversation.
3. **The main agent reviews** the diff, runs `bundle exec rake test`, and tries the
   behaviour. Problems go back to the same sub-agent as a new brief.

| Sub-agent    | Model  | Use for                                         |
| ------------ | ------ | ----------------------------------------------- |
| `ruby-coder` | sonnet | All Ruby: `lib/`, `test/`, `examples/`, gemspec |

Definitions live in `.claude/agents/`. Add a row here when adding one.
Docs-only edits don't need a hand-off.

## TDD is required

Every behaviour change, bug fixes included, goes in small cycles:

1. **Red**: write one test and run it. It must fail for the expected reason.
2. **Green**: write the least code that passes.
3. **Refactor**: tidy up with the whole suite green.

Never write production code without a failing test, and never weaken or delete a
test to get to green.

## Commands

```sh
bundle install                                   # setup
bundle exec rake test                            # whole suite (also the default task)
bundle exec ruby -Ilib -Itest test/kudamono/canvas_test.rb            # one file
bundle exec ruby -Ilib -Itest test/kudamono/canvas_test.rb -n /wide/  # one test
ruby -Ilib examples/counter.rb                   # run an example (needs a real terminal)
ls | ruby -Ilib examples/picker.rb               # an inline one, in a pipe
gem build kudamono.gemspec                       # check packaging
```

## Rules

- **No runtime dependencies.** Only core Ruby and *default* gems (such as
  `io/console`). Bundled gems like `reline` or `curses` don't qualify.
  Development uses only `test-unit` and `rake`.
- **The DSL is the product.** Before adding a public method, write the app code you
  would like to read. Prefer an option on an existing word to a new word.
- **Primitives only.** The view words are the layouts `vertical`, `horizontal`, `grid`
  and `overlay`, and the widgets `label`, `input`, `button` and `draw`. Anything that can be
  a helper method combining them belongs in `examples/`, not in `lib/`.
- Only `Terminal` touches the TTY and reads `ENV`. Everything else must be testable without one.
- Text is measured in terminal columns with `Kudamono::Width`, never `String#length`.
- Control characters in app text must never reach the terminal.
- The terminal is always restored on exit, including after exceptions.
- Files start with `# frozen_string_literal: true`; one main constant per file, and
  its path matches its name (`Kudamono::Canvas` is `lib/kudamono/canvas.rb`).
- Tests mirror `lib/`: `test/kudamono/<name>_test.rb`, using `Test::Unit::TestCase`
  and `test "description" do`. Test apps through `Kudamono::Testing`.
- User-visible changes update `doc/REFERENCE.md` and `CHANGELOG.md`, and `doc/USAGE.md` when the guide should show them.
  `README.md` stays short: what Kudamono is, how to install it, one example and links.
- A new version in `lib/kudamono/version.rb` is published to RubyGems.org as soon as it
  reaches `master` and CI passes. Bump it only when asked to release.

## Architecture

```
key bytes -> Terminal -> Keys -> App (focused widget -> layouts around it -> bindings -> defaults)
other threads -> post { } -> App   | both mutate State
                                   v
              view block -> widget tree -> Canvas -> Painter -> Terminal
```

A key with modifiers that nothing takes goes through that chain again as `Keys.plain`.
A click goes to what the canvas has at that cell (`Canvas#at`), and then outwards.
The first key of a sequence such as `"g g"` goes through the chain too; the next one goes to the sequences before all else.

`Painter` compares each canvas with the last one and writes the difference: with absolute
positions, or relative ones for an inline app, which doesn't know its row and so leaves the
cursor on the first row of its region after every paint. Only a full-screen app therefore shows the terminal's own cursor in
the focused input; the canvas holds a drawn one for both. What a run turns on in the
terminal is in `Terminal.mode`, and `Terminal.unmode` has to undo all of it.

`say` builds widgets apart from the view, which the painter prints above an inline app. It has to
erase the region and draw it again below, as only new lines at the bottom make the terminal scroll.

`post` queues a block and wakes `Terminal#read` through a pipe. The app's own thread
runs it, so state only changes on that thread. Each step of `Runtime` goes in this
order: size, keys, posts, timers, paint.

The view is rebuilt from state after every event, and when the size changes. Just
before that, `Watcher` runs the `on(change:)` blocks of the state that changed. Widgets
are short-lived; anything that must persist lives in `State` or in the app's
per-widget memory, which is dropped when the widget leaves the view. What the view asks about itself,
such as `focused?` and `help`, is only known once it is built, so `Runtime` builds it again when the answer
turns out to be another. What is only known once it is drawn, such as `hovered?` and the keys that a scrolling
list takes, has the view drawn aside first, when it matters. `draw` blocks run on every paint, not on every build.
