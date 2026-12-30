# frozen_string_literal: true

# A file browser with two panes: `ruby examples/files.rb [folder or file]`.
require_relative "../lib/kudamono"
require "shellwords"

Files = Kudamono.app do
  title "Files"
  # `kind` says what `lines` are: :text, :folder or :note.
  state folder: "/", entries: [], selected: 0, kind: :note, lines: [], line: 0,
        status: nil, unlisted: nil, split: nil, relisted: false, cut: false

  on(change: %i[folder selected]) do
    # Not a move to another entry: `relist` has seen to the line and the status.
    next state.relisted = false if state.relisted

    state.line = 0
    state.status = state.unlisted
    show
  end
  on("e", help: "edit") { edit }
  on("y", help: "copy") do
    copy path
    state.status = "copied #{path}"
  end
  on("q", :esc, help: "quit") { quit }

  # Where to start: a folder, or the folder of a file with the file selected.
  def visit(path)
    path = File.absolute_path(path)
    return browse(path) if File.directory?(path)

    folder = File.dirname(path)
    folder = File.dirname(folder) until File.directory?(folder)
    found = File.exist?(path)
    browse(folder, from: (File.basename(path).dup.force_encoding(Encoding::UTF_8) if found))
    state.status = "cannot open #{path}" unless found
  end

  def browse(folder, from: nil, at: 0)
    state.folder = File.expand_path(folder).dup.force_encoding(Encoding::UTF_8)
    parent = state.folder == "/" ? [] : ["../"]
    names = entries(state.folder, from)
    # Kept apart from the status, which a move clears.
    state.unlisted = ("cannot open #{state.folder}" unless names)
    state.status = state.unlisted if state.unlisted
    state.entries = parent + (names || [])
    state.selected = state.entries.index(from) || at.clamp(0, [state.entries.size - 1, 0].max)
    state.line = 0
    show
  end

  # The folders and then the files in a folder; nil if it can't be read. Of the hidden
  # names only `keep` is listed, the entry that is to be selected.
  def entries(folder, keep = nil)
    names = Dir.children(folder, encoding: Encoding::UTF_8)
    names.reject! { |name| name.start_with?(".") && keep != name && keep != "#{name}/" }
    folders, files = names.partition { |name| File.directory?(File.join(folder, name)) }
    folders.sort.map { |name| "#{name}/" } + files.sort
  rescue SystemCallError
    nil
  end

  def path = File.expand_path(File.join(state.folder, state.entries[state.selected].to_s))

  def show
    state.kind, state.lines, state.cut = read(path)
  end

  def read(path)
    stat = File.stat(path)
    if stat.directory?
      names = entries(path)
      return [:note, ["cannot be read"]] unless names

      return names.empty? ? [:note, ["nothing to list"]] : [:folder, names]
    end
    # A FIFO or a device may never end.
    return [:note, ["not a regular file"]] unless stat.file?

    # A byte more than is shown tells of a cut, as a size such as that of a file in /proc can't.
    limit = 256 * 1024
    data = File.binread(path, limit + 1).to_s
    cut = data.bytesize > limit
    data = data.byteslice(0, limit)
    return [:note, ["empty file"]] if data.empty?
    return [:note, ["binary file"]] if data.include?("\0")

    data = without_cut_character(data) if cut
    [:text, data.force_encoding(Encoding::UTF_8).scrub.lines(chomp: true), cut]
  rescue SystemCallError
    [:note, ["cannot be read"]]
  end

  # Without the start of a character whose other bytes were not read.
  def without_cut_character(data)
    data.sub(/(?:[\xC2-\xDF]|[\xE0-\xEF][\x80-\xBF]?|[\xF0-\xF4][\x80-\xBF]{0,2})\z/n, "")
  end

  # A file of which only the start was read says so, as its end would else pass for the end.
  def text_title = "#{File.basename(path)}#{" (first 256 KB)" if state.cut}"

  def open_entry
    # A pattern would raise on a name that is not valid UTF-8.
    name = state.entries[state.selected]
    if name == "../" then leave
    elsif name&.end_with?("/") then browse(path)
    else focus :text
    end
  end

  def leave
    browse(File.dirname(state.folder), from: "#{File.basename(state.folder)}/") unless state.folder == "/"
  end

  def edit
    return state.status = "cannot edit #{path}" unless File.file?(path)

    editor = ENV.values_at("VISUAL", "EDITOR").find { |value| !value.to_s.strip.empty? } || "vi"
    ran = run_editor(editor)
    relist
    state.status = "cannot run #{editor}" if ran.nil?
  end

  # The editor may have made, removed or renamed files.
  def relist
    name = state.entries[state.selected]
    at = state.selected
    line = state.line
    browse(state.folder, from: name, at: at)
    if state.entries[state.selected] == name
      state.line = line.clamp(0, [state.lines.size - 1, 0].max)
    else
      state.status = state.unlisted
    end
    state.relisted = state.selected != at
  end

  # nil if the editor cannot be run, as `system` says.
  def run_editor(editor)
    words = Shellwords.split(editor)
    suspend { system(*words, path) }
  rescue ArgumentError # an unmatched quote
    nil
  end

  # The rows of a pane, inside its border and above the status line.
  def page = [screen.height - 3, 1].max

  # The keys that move through `count` rows from `at`, giving the block the new row.
  def list_keys(at, count, &move)
    last = [count - 1, 0].max
    to = { up: at - 1, down: at + 1, page_up: at - page, page_down: at + page, home: 0, end: last }
    keys = to.transform_values { |row| -> { move.call(row.clamp(0, last)) } }
    keys.merge! "g g" => keys[:home], "g e" => keys[:end]
    # A drag that starts in a pane is not for the line between them.
    keys.merge(click: ->(row) { move.call(row) if row }, drag: ->(*) {})
  end

  # The footer shows these once a "g" waits for the next key.
  def ends_help = { "g g" => "top", "g e" => "end" }

  def frame(pane) = { border: :round, fg: focused?(pane) ? :cyan : :bright_black }

  # The selected row is reversed, and dimmer in a pane without the focus.
  def marked(chosen, pane) = { reverse: chosen, dim: chosen && !focused?(pane) }

  # A name, a path or a line may hold a line break or an escape sequence that moves down,
  # which would give it a second row. Only for the latter are the colours given up.
  def one_row(text)
    text = text.scrub.gsub(/\R/, " ")
    seen = Kudamono::Width.clean(text)
    seen.include?("\n") ? seen.tr("\n", " ") : text
  end

  # A line with each tab taken to the next multiple of 4 columns.
  def expand_tabs(line)
    *cells, last = line.scrub.split("\t", -1).map { |cell| one_row(cell) }
    cells.map { |cell| cell + " " * (4 - (Kudamono::Width.of(Kudamono::Width.clean(cell)) % 4)) }.join + last.to_s
  end

  def name_label(name, **look)
    folder = name.end_with?("/")
    label " #{one_row(name)}", wrap: :middle, fg: (:blue if folder), bold: folder, **look
  end

  def text_row(index)
    line = state.lines[index]
    look = marked(index == state.line && state.kind != :note, :text)
    case state.kind
    when :folder then name_label(line, **look)
    when :note then label " #{line}", wrap: :ellipsis, dim: true
    else
      horizontal gap: 1 do
        label index + 1, width: state.lines.size.to_s.size + 1, align: :right, dim: true
        label expand_tabs(line), wrap: :ellipsis, grow: 1, **look
      end
    end
  end

  # The line between the panes. A drag from here is the only one that the panes don't keep.
  def divider
    draw width: 1, fg: :bright_black do |area|
      area.write(0, area.height / 2, "⋮")
    end
  end

  # The column of the divider, kept where both panes are on the screen.
  def on_screen(column) = column.clamp(10, [screen.width - 20, 10].max)

  def footer = help.map { |keys, text| "#{keys.first}: #{text}" }.join("  ")

  view do
    resize = ->(x, _) { state.split = on_screen(x) }
    # The stored column stays, so that widening the terminal brings it back.
    split = state.split && on_screen(state.split)
    horizontal grow: 1, keys: { drag: resize } do
      moves = list_keys(state.selected, state.entries.size) { |row| state.selected = row }
      # A third of the screen up to 30 columns, until it has been dragged.
      vertical name: :files, width: split, grow: 1, max_width: split || 30,
               title: File.basename(state.folder), **frame(:files), count: state.entries.size, scroll_to: state.selected,
               keys: moves.merge(enter: -> { open_entry }, left: -> { leave },
                                double_click: ->(row) { open_entry if row }),
               help: { **ends_help, tab: "pane", enter: "open" } do |index|
        name_label(state.entries[index], **marked(index == state.selected, :files))
      end
      divider
      vertical name: :text, grow: 2, title: text_title, **frame(:text),
               count: state.lines.size, scroll_to: state.line, scrollbar: true,
               keys: list_keys(state.line, state.lines.size) { |row| state.line = row },
               help: { **ends_help, tab: "pane" } do |index|
        text_row(index)
      end
    end
    # A message takes the room it needs, and the path the room that the keys leave.
    said = state.status
    horizontal gap: 2 do
      label one_row(said || path), wrap: :middle, grow: (1 unless said)
      label footer, wrap: :ellipsis, dim: true, align: :right, grow: (1 if said)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  app = Files.new
  app.visit(ARGV.fetch(0, "."))
  app.run(mouse: true)
end
