# frozen_string_literal: true

require_relative "delay"
require_relative "error"
require_relative "field"
require_relative "help"
require_relative "keys"
require_relative "sequence"
require_relative "state"
require_relative "theme"
require_relative "widgets/input_history"
require_relative "widgets/input_selection"
require_relative "widgets/kill_buffer"
require_relative "width"

module Kudamono
  # Everything an app instance has to remember. Kept in one object so that
  # the only private name an app can clash with is `kudamono`.
  class Context
    # What a symbol block is called on. A Symbol proc has no API for its name,
    # so this learns it by being called, and may then call a private method.
    class Forwarder < BasicObject
      def initialize(target, args)
        @target = target
        @args = args
      end

      def method_missing(name) = @target.__send__(name, *@args.take(required(name)))

      private

      # Only what the method can't do without, so that one that needs nothing
      # gets nothing. Asked through Kernel, as the app may have its own `method`.
      def required(name)
        parameters = ::Kernel.instance_method(:method).bind_call(@target, name).parameters
        parameters.count { |kind, _| kind == :req }
      rescue ::NameError
        0
      end
    end

    # The identity of a widget the app gave no name; never equal to a name.
    Anonymous = Data.define(:site, :occurrence)

    # The columns that a notification is cut to.
    NOTIFICATION_COLUMNS = 200
    NEEDS_INLINE = "say needs an inline app: run(inline: true)"

    # What one app class declares, in one object so that the class's own instance
    # variables can't clash with it.
    Words = Struct.new(:title, :view, :catch_all, :defaults, :bindings, :helps, :watchers, :timers, :themes) do
      def self.blank = new(nil, nil, nil, {}, {}, {}, {}, [], {})
    end

    # Keys that the terminal sends as the same byte as another one.
    SAME_BYTE = %w[i tab j enter m enter h backspace].each_slice(2).flat_map do |letter, key|
      [[:"ctrl_#{letter}", key.to_sym], [:"alt_ctrl_#{letter}", :"alt_#{key}"]]
    end.to_h.freeze
    # Ctrl with these digits sends the byte of Esc or Backspace, so a range leaves them out too.
    LEFT_OUT_OF_RANGES = (SAME_BYTE.keys + %i[ctrl_3 ctrl_8 alt_ctrl_3 alt_ctrl_8]).freeze
    # Ctrl with these sends a byte that the parser names otherwise.
    CTRL_MARKS = {
      "/" => "ctrl_underscore", "_" => "ctrl_underscore", "\\" => "ctrl_backslash", "]" => "ctrl_right_bracket",
      "^" => "ctrl_caret", "@" => "ctrl_space", "[" => "esc", "?" => "backspace", "2" => "ctrl_space",
      "3" => "esc", "4" => "ctrl_backslash", "5" => "ctrl_right_bracket", "6" => "ctrl_caret",
      "7" => "ctrl_underscore", "8" => "backspace", "~" => "ctrl_caret"
    }.flat_map do |mark, key|
      [[:"ctrl_#{mark}", key.to_sym], [:"alt_ctrl_#{mark}", :"alt_#{key}"]]
    end.to_h.freeze
    NAMES = SAME_BYTE.merge(CTRL_MARKS, space: " ").freeze

    # The key that `name`, as written in `on`, stands for: the parser gives typed
    # characters as strings and every other key as a symbol. A sequence of keys, such
    # as "g g", is one frozen string.
    def self.binding_key(name)
      unless name.is_a?(String) || name.is_a?(Symbol) || name.is_a?(Numeric)
        raise ArgumentError, "#{name.inspect} is no key"
      end

      parts = name.is_a?(String) && Sequence.parts(composed(name))
      return parts.map { |part| Sequence.written(binding_key(part)) }.join(" ").freeze if parts

      text = shifted(lower_control(composed(name.to_s)))
      return text if cluster?(text)
      return NAMES.fetch(text.to_sym) { spelled_space(text) } if text.length > 1
      return text unless text.match?(/\A[\x00-\x1F\x7F]\z/)

      parser = Keys.new
      (parser.feed(text) + parser.flush).first
    end

    # The parser names the space bar with a modifier, which `on` may write as typed.
    def self.spelled_space(name) = name.sub(/_ \z/, "_space").to_sym

    # Control takes no notice of the case of a letter.
    def self.lower_control(name) = name.sub(/\A((?:alt_)?ctrl_)([A-Z])\z/) { "#{$1}#{$2.downcase}" }

    # The parser gives a letter typed with Shift as its capital, and Shift+Space as a space.
    def self.shifted(name)
      name.sub(/\A(alt_)?shift_(space|\p{Ll})\z/) do |whole|
        alt, key = $1, $2
        next "#{alt}space" if key == "space"

        capital = key.upcase
        capital.length == 1 && capital != key ? "#{alt}#{capital}" : whole
      end
    end

    # A character of several code points, which the parser gives as one key.
    def self.cluster?(text) = !text.ascii_only? && text.grapheme_clusters.size == 1

    # Yields what `keys` stands for: arrays, ranges and other enumerables stand for
    # what is in them, however deep. `word` is the one that was given them.
    def self.each_of(keys, word, &block)
      case keys
      when Hash, Struct then yield keys
      when Range then each_in_range(keys, word, &block)
      when Enumerable
        refuse_endless(keys, word) if keys.respond_to?(:size) && keys.size == Float::INFINITY
        keys.each { |key| each_of(key, word, &block) }
      else yield keys
      end
    end

    # A range of control keys is not meant to take over Tab, Enter, Backspace and Esc.
    def self.each_in_range(range, word, &block)
      refuse_endless(range, word) if range.end.nil? || range.end == Float::INFINITY
      raise ArgumentError, "#{word} can't take (#{range.inspect}), which has no beginning" if range.begin.nil?

      unless range.begin.respond_to?(:succ)
        raise ArgumentError, "#{word} can't take (#{range.inspect}), which can't be counted"
      end

      (numbered(range) || range).each do |key|
        each_of(key, word, &block) unless LEFT_OUT_OF_RANGES.include?(lower_control(key.to_s).to_sym)
      end
    end

    # Ruby counts from "f1" to "f12" as strings, which gives no f10 to f12 and much
    # else, so names that differ in their number are counted by it.
    def self.numbered(range)
      from, to = [range.begin, range.end].map { |name| numbered_name(name) }
      return unless from && to && from[1] == to[1]

      numbers = Range.new(from[2].to_i, to[2].to_i, range.exclude_end?)
      numbers.lazy.map { |number| "#{from[1]}#{number.to_s.rjust(from[2].size, "0")}" }
    end

    def self.numbered_name(name)
      /\A(.*\D)(\d+)\z/m.match(name.to_s) if name.is_a?(String) || name.is_a?(Symbol)
    end

    def self.refuse_endless(keys, word)
      raise ArgumentError, "#{word} can't take the endless #{keys.inspect}"
    end

    # As the parser has typed text: UTF-8, with accents composed. It leaves a single
    # code point as typed, though NFC changes a few, so only clusters are composed.
    def self.composed(text)
      return text if text.ascii_only?

      utf8 = Width.utf8(text)
      utf8.grapheme_clusters.size < utf8.length ? utf8.unicode_normalize(:nfc) : utf8
    end
    private_class_method :composed, :spelled_space, :lower_control, :shifted, :cluster?, :each_in_range, :numbered,
                         :numbered_name, :refuse_endless

    # Stands in `covered` for a layer that covered `keys` while nothing had focus.
    Blur = Data.define(:keys)

    # `covered` holds what had focus before a layer covered it, newest last: keys
    # or a Blur. `reachable` is what could be focused when focus was last settled.
    attr_reader :state, :posts, :covered
    attr_accessor :focus, :blurred, :reachable, :redraw
    attr_reader :quit
    # What `after` was asked for and has not yet run, in the order asked.
    attr_reader :delays
    # What the pointer is over, as `Pointer#hovered` gives it.
    attr_accessor :hover
    # The text last copied, as UTF-8.
    attr_reader :copied
    # What `progress` was last told: nil, true or a number from 0 to 1.
    attr_reader :progress
    # `wake` ends the runtime's wait; it is nil when nothing is running.
    attr_writer :screen, :wake
    # :light or :dark.
    attr_reader :background
    # Gives the terminal back around a block; nil without a terminal.
    attr_writer :suspender
    # What `help` says until the next view is built.
    attr_writer :help

    def initialize(defaults, themes = {})
      @themes = themes
      @background = :dark
      @theme = nil
      @state = State.new(defaults)
      @focus = nil
      @hover = Set[]
      @blurred = false
      @covered = []
      @reachable = nil
      @quit = false
      @over = false
      @redraw = false
      @posts = Queue.new
      @wake = nil
      @delays = []
      # What `say` has built, waiting to be painted.
      @said = []
      # Both nil outside of a run.
      @clock = @inline = nil
      @aside = false
      @drawing = false
      @suspender = nil
      @help = [].freeze
      @help_asked = false
      @copied = @unsent = nil
      @kill = Widgets::KillBuffer.new
      # What `notify` was asked for and has not gone out.
      @notifications = []
      @progress = nil
      @memory = {}
      @used = Set.new
      # Where named lists are scrolled to, apart from the inputs' memory.
      @positions = {}
      # The moves of `scroll` for lists that the view doesn't have yet, by name.
      @waiting = {}
      @placed = Set.new
      @containers = []
      @asked = []
      # What `focus` asked for from outside the view, until it is settled.
      @sought = nil
      @occurrences = Hash.new(0)
    end

    # May be called from any thread and from signal handlers, so it takes no lock.
    def post(block)
      # Nothing would run it, so it would only pile up.
      return if @quit || @over

      @posts << block
      # Read once: the runtime may clear it from another thread.
      wake = @wake
      wake&.call
      nil
    end

    def help
      @help_asked = true
      @help
    end

    # Takes what `help` says for the view just built; true if the build asked and
    # was told otherwise, so has to be done again.
    def outdated_help?(help)
      outdated = @help_asked && help != @help
      @help = help
      outdated
    end

    def quit=(value)
      @quit = value
      @delays.clear if value
    end

    def after(seconds, block)
      unless seconds.is_a?(Numeric) && seconds.real? && seconds.finite? && !seconds.negative?
        raise ArgumentError, "after needs a number of seconds of 0 or more, not #{seconds.inspect}"
      end
      raise ArgumentError, "after needs a block" unless block
      # Each build would add one.
      raise Error, "after can't be used inside view" if building?

      delay = Delay.new(@delays, seconds, block)
      # Nothing would run it after the end, so it is not kept.
      return delay if @quit || @over

      delay.start(@clock.call) if @clock
      @delays << delay
      delay
    end

    # Builds what the block adds apart from the view, to be printed.
    def say(&block)
      raise Error, "say can't be used inside view" if building?
      # Nothing would print it after a quit, unless this run is over: then the next does.
      return if @quit && !@over
      raise Error, NEEDS_INLINE if @inline == false

      # Outside of a run the background it will be printed on isn't known yet, and
      # colours are settled as widgets are built, so it is built for each.
      backgrounds = asks_background? && !@clock ? %i[light dark] : [@background]
      @said << backgrounds.to_h { |background| [background, built_on(background, &block)] }
      nil
    end

    # The answer to the question about the background can come after a `say` in a
    # run, which was built only once.
    def take_said = @said.shift(@said.size).map { |roots| roots.fetch(@background) { roots.values.first } }

    # Delays asked for before the run count from here.
    def begin_run(clock, inline)
      raise Error, NEEDS_INLINE unless inline || @said.empty?

      @inline = inline
      @clock = clock
      @delays.each { |delay| delay.start(clock.call) }
    end

    # nil for an app without one, which then pays nothing for it.
    def theme = (@theme ||= Theme.new(@themes, @background) unless @themes.empty?)

    # Whether any colour depends on the background, which is then worth asking about.
    def asks_background? = @themes.key?(:light) || @themes.key?(:dark)

    def background=(background)
      @background = background
      @theme = nil
    end

    def themed(options) = theme ? theme.resolve(options) : options

    def themed_spans(content) = theme ? theme.spans(content) : content

    def suspend(app, &block)
      # Only a symbol block needs the app: any other keeps its own self.
      run = symbol_block?(block) ? -> { run_block(app, block) } : block
      @suspender ? @suspender.call(&run) : run.call
    end

    def copy(text)
      @copied = @unsent = Width.utf8(text.to_s).freeze
    end

    # What has been copied since the last call, or nil.
    def take_unsent
      text = @unsent
      @unsent = nil
      text
    end

    def notify(text)
      line = Width.clean(text.to_s).tr("\n", " ")
      @notifications << Width.truncate(line, NOTIFICATION_COLUMNS).freeze
    end

    # What has been asked for since the last call.
    def take_notifications = @notifications.shift(@notifications.size)

    def progress=(value)
      @progress = case value
                  when nil, false then nil
                  when true then true
                  else fraction(value)
                  end
    end

    def finish_run
      @over = true
      @clock = @inline = nil
      @delays.clear
      @said.clear
      # It goes away with the app, as the terminal has been told.
      @progress = nil
    end

    # Undoes the quit that ended an earlier run; one made before the first run holds.
    def restart
      @hover = Set[]
      if @over && @quit
        @posts.clear
        @quit = false
      end
      @over = false
    end

    def screen = @screen || raise(Error, "the screen size isn't known until the app runs")

    # Runs an app block with the app as self. A symbol block such as `&:quit`
    # would go to the first argument, so it names a method of the app instead.
    def run_block(app, block, *args)
      return block.call(Forwarder.new(app, args)) if symbol_block?(block)

      app.instance_exec(*fitting(block, args), &block)
    end

    # The key of the widget called `name`.
    def key_for(name)
      return symbol(name) if name.respond_to?(:to_sym)

      symbol(name.to_s) if name
    end

    def hovered?(name, index)
      key = key_for(name)
      return @hover.none?(Symbol) if key.nil? && index.nil?

      @hover.include?(index ? [key, index] : key)
    end

    # Focuses the widget with that key; nil removes focus.
    def focus_on(key)
      @previous ||= [@focus, @blurred]
      @asked << key
      @focus = key
      @blurred = key.nil?
    end

    # Focus asked for by the app. One from outside the view is to be brought into sight, even
    # if it had the focus already; a view may ask in every build, and must not pin its lists.
    def seek(key)
      @sought = key unless building?
      focus_on(key)
    end

    def take_sought
      key = @sought
      @sought = nil
      key
    end

    # The focus from before the requests that haven't been settled yet.
    def previous_focus = @previous&.first

    def previously_blurred? = @previous&.last

    # Leaves the move for the next draw. A list that the view has yet to show gets it
    # with the next build; a name that build lacks is ignored.
    def scroll(name, by)
      key = key_for(name)
      list = @positions[key]&.[](:scroll)
      # One that isn't there yet may be of either kind.
      kinds = list ? [list.class] : [Widgets::ScrollState, Widgets::ScrollColumns]
      raise ArgumentError, "can't scroll by #{by.inspect}" unless kinds.any? { |kind| kind.move?(by) }

      list ? list.push(by) : (@waiting[key] ||= []) << by
    end

    def settle_focus
      @previous = nil
      @asked.clear
    end

    # Whether something asked for since the focus was settled can be had.
    def asked?(present) = @asked.any? { |key| key.nil? || present.include?(key) }

    def asked_for?(key) = @asked.include?(key)

    # Asking for a name the view lacks leaves what was asked for before it.
    def drop_missing_requests(present)
      return if @focus.nil? || present.include?(@focus)

      index = @asked.rindex { |key| key.nil? || present.include?(key) } or return
      @focus = @asked[index]
      @blurred = @focus.nil?
    end

    # Asking for a widget that is in the view but can't have the focus now, hidden or
    # covered, leaves what was asked for before it, or else the focus as it was.
    def drop_unreachable_requests(present, reachable)
      return unless present.include?(@focus) && !reachable.include?(@focus) && @asked.include?(@focus)

      index = @asked.rindex { |key| key.nil? || reachable.include?(key) }
      @focus = index ? @asked[index] : previous_focus
      @blurred = index ? @focus.nil? : previously_blurred?
    end

    # In a counted list the row tells widgets apart, as the rows built change.
    def anonymous_key(site)
      site = [*site, @row] if @row
      Anonymous.new(site, @occurrences[site] += 1)
    end

    # Collects the widgets the block adds.
    def build(root)
      @containers = [root]
      @occurrences.clear
      @used.clear
      @placed.clear
      @row = nil
      @help_asked = false
      yield
      root
    ensure
      @containers = []
    end

    def add(node)
      parent = @containers.last or raise Error, "widgets can only be used inside view"
      parent << node
      node
    end

    def nest(app, node, name: nil, keys: nil, &block)
      node.key = key_for(name) if name
      node.keys = key_actions(app, keys) unless keys.nil?
      node.position = position_of(node.key) if node.remembers_position?
      # Before a counted list works out which rows to build.
      node.queue(@waiting.delete(node.key) || []) if node.is_a?(Widgets::Scrolled)
      add(node)
      @containers.push(node)
      begin
        # A symbol block has nothing to be yielded to.
        symbol_block?(block) ? run_block(app, block) : yield if block
      ensure
        @containers.pop
      end
      node
    end

    # A `draw` block runs at paint time, when there are no containers to tell by
    # that it is part of the view.
    def run_draw(app, block, area)
      outer = @drawing
      @drawing = true
      run_block(app, block, area)
    ensure
      @drawing = outer
    end

    # Nests only the children of `list` that can be in sight, out of `count`.
    def repeat(app, list, count, name:, keys:, &block)
      unless count.is_a?(Integer) && !count.negative?
        raise ArgumentError, "count needs an Integer of 0 or more, not #{count.inspect}"
      end

      nest(app, list, name: name, keys: keys) do
        # What is printed has no screen to fit.
        list.window(count, @aside ? count : screen.height).each { |index| add_row(app, list, index, block) } if block
      end
    end

    # What an input is built with. `source` holds the `in:` and `name:` it was given.
    def binding_for(app, key, block, source)
      bound = source.key?(:in) ? { state: Field.new(source[:in], key) } : state_binding(key)
      id = key_for(source[:name]) || (source.key?(:in) ? bound[:state].identity : bound[:field])
      on_enter = block && ->(*args) { run_block(app, block, *args) }
      edited = source.key?(:in) ? bound[:state].identity : bound[:field]
      { key: id, **bound, memory: memory_of(id, edited), on_enter: on_enter, copy: method(:copy), kill: @kill }
    end

    # Has the next edit of the input called `key` start a step of its own.
    def interrupt_history(key)
      memory = @memory[key]
      Widgets::InputHistory.new(memory).interrupt if memory
    end

    # Drops what is remembered about inputs and lists the latest build didn't have.
    def forget_unused
      @memory.select! { |key, _| @used.include?(key) }
      @positions.select! { |key, _| @placed.include?(key) }
      @waiting.clear
    end

    private

    def fraction(value)
      number = value.is_a?(Numeric) && value.real? && !(value.respond_to?(:nan?) && value.nan?)
      return value.clamp(0, 1) if number

      raise ArgumentError, "progress needs a number, true or nil, not #{value.inspect}"
    end

    # A name may be bytes that its encoding doesn't allow, such as a file name, or
    # UTF-8 under the US-ASCII of the C locale.
    def symbol(name)
      return name.to_sym unless name.is_a?(String) && !name.valid_encoding?

      utf8 = name.dup.force_encoding(Encoding::UTF_8)
      (utf8.valid_encoding? ? utf8 : name.b).to_sym
    end

    # Whether what runs is part of the view, which every build or paint runs again.
    def building? = !@containers.empty? || @drawing

    # The widgets of the block, built aside with the colours of `background`.
    def built_on(background, &block)
      unless background == @background
        kept = [@background, @theme]
        self.background = background
      end
      Widgets::Vertical.new.tap { |root| aside(root, &block) }
    ensure
      @background, @theme = kept if kept
    end

    # Collects the widgets the block adds, leaving what is remembered about the
    # view's own alone: these are drawn once and never focused.
    def aside(root)
      kept = [@used, @placed, @positions, @waiting, @memory, @occurrences]
      @used, @placed, @positions, @waiting, @memory, @occurrences = Set.new, Set.new, {}, {}, {}, Hash.new(0)
      @containers = [root]
      @aside = true
      yield
    ensure
      @containers = []
      @aside = false
      @used, @placed, @positions, @waiting, @memory, @occurrences = kept
    end

    # What the input of that id remembers, `edited` being what it edits now.
    def memory_of(id, edited)
      memory = @memory[id] ||= {}
      # Only the first of the inputs that share an id, or they would take turns.
      follow(memory, edited) if @used.add?(id)
      memory
    end

    # A fixed name can move on to another object, which must not get the steps to
    # undo, or the selection, of the one before.
    def follow(memory, edited)
      if memory.key?(:edited) && memory[:edited] != edited
        Widgets::InputHistory.new(memory).clear
        Widgets::InputSelection.new(memory).clear
        %i[recall cursor first column].each { |name| memory.delete(name) }
      end
      memory[:edited] = edited
    end

    def state_binding(key)
      raise ArgumentError, "input needs the name of a state, not #{key.inspect}" unless key.respond_to?(:to_sym)

      { state: state, field: key.to_sym }
    end

    # Of lists with the same name, only the first has one.
    def position_of(key)
      @positions[key] ||= {} if @placed.add?(key)
    end

    def add_row(app, list, index, block)
      outer = @row
      @row = [outer, index]
      before = list.children.size
      symbol_block?(block) ? run_block(app, block, index) : block.call(*fitting(block, [index]))
      added = list.children.size - before
      return if added == 1

      raise Error, "each call of a count block must add one widget; index #{index} added #{added}"
    ensure
      @row = outer
    end

    # A layout's `keys:` as it looks them up, with blocks ready to be called.
    def key_actions(app, keys)
      raise ArgumentError, "keys needs a hash, not #{keys.inspect}" unless keys.is_a?(Hash)

      keys.each_with_object({}) do |(names, block), actions|
        action = block && key_action(app, block)
        Context.each_of(names, "keys") { |name| actions[Context.binding_key(name)] = action }
      end
    end

    def key_action(app, block)
      block = block.to_proc if block.is_a?(Symbol) || block.is_a?(Method)
      raise ArgumentError, "keys needs blocks, not #{block.inspect}" unless block.is_a?(Proc)

      ->(*arguments) { run_block(app, block, *arguments) }
    end

    # A lambda is as strict as a method, so it only gets as many as it can take.
    def fitting(block, args)
      return args unless block.lambda?

      kinds = block.parameters.map(&:first)
      kinds.include?(:rest) ? args : args.take(kinds.count { |kind| %i[req opt].include?(kind) })
    end

    # What `&:name` makes, unlike any block written out or taken from a method.
    def symbol_block?(block) = block.lambda? && block.source_location.nil? && block.arity == -2
  end
end
