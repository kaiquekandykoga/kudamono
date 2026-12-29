# Kudamono

[![Gem Version](https://badge.fury.io/rb/kudamono.svg)](https://rubygems.org/gems/kudamono)
[![Release](https://github.com/kaiquekandykoga/kudamono/actions/workflows/release.yml/badge.svg)](https://github.com/kaiquekandykoga/kudamono/actions/workflows/release.yml)

A compact terminal UI framework for Ruby. You declare state, key bindings,
timers and a view; Kudamono draws the view again after every event and writes
only what changed. It has no runtime dependencies and needs Ruby 3.2 or newer.

![A file browser made with Kudamono: a list of files on the left, the text of the selected one on the right](doc/screenshot.png)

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

The [other examples](doc/USAGE.md#examples) are a todo list, a form, a file browser, a fuzzy picker for pipes, a chat, charts
and more.

## Documentation

- [Usage](doc/USAGE.md): a practical guide, from layouts and forms to background work and testing.
- [Reference](doc/REFERENCE.md): every word, option and key, in depth.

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
