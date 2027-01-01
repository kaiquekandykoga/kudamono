# frozen_string_literal: true

# A chat with a made-up companion: `ruby examples/chat.rb`. Alt+Enter breaks a line,
# and Up brings back what was sent.
require_relative "../lib/kudamono"

Chat = Kudamono.app do
  title "Chat"
  theme you: :cyan, mika: :magenta, muted: :bright_black
  # `waiting` counts the messages that Mika has yet to answer.
  # `sent` is what Up brings back.
  state messages: [["Mika", "Hi! What are you working on?"]], draft: "", sent: [], waiting: 0

  on(:esc, help: "quit") { quit }
  on(:page_up, :page_down, help: "scroll") { |key| scroll :messages, key }
  # What the draft doesn't have the focus to take, as after a click on the messages.
  on(:paste) { |text| write(text) }
  on { |key| write(key) if key.is_a?(String) }
  on(:enter) { send_draft }
  on(:backspace) { erase }

  def erase
    return if state.draft.empty?

    state.draft = state.draft.grapheme_clusters[0...-1].join
    focus :draft
  end

  # Goes on at the end of the draft.
  def write(text)
    state.draft += text
    focus :draft
  end

  # The input records what it submits itself; this does the same for a draft sent without it.
  def send_draft
    draft = state.draft
    state.sent << draft.dup if draft.match?(/[^[:space:]]/) && draft != state.sent.last
    send_message(draft)
  end

  def send_message(text)
    # Without the spaces around it, Unicode ones too; nil if that is all there is.
    message = text[/[^[:space:]](?:.*[^[:space:]])?/m]
    # The input has recorded what it submitted, even if blank, and Up is not to bring that back.
    return state.sent.delete(text) unless message

    state.messages << ["You", message]
    state.draft = ""
    state.waiting += 1
    focus :draft
    scroll :messages, :end
    after(1.5) { answer(message) }
  end

  def answer(message)
    state.waiting -= 1
    state.messages << ["Mika", reply_to(message)]
  end

  def reply_to(message)
    return "Good question. What would you try first?" if message.end_with?("?", "？", "؟")

    replies = ["Nice. How is it going?", "Tell me more.", "I would love to see that.", "And then?"]
    replies[state.messages.size / 2 % replies.size]
  end

  def footer = help.map { |keys, text| "#{keys.join("/")}: #{text}" }.join("  ")

  view do
    # To type at once: the messages can have the focus too, and come first.
    focus(:draft) if focused?(nil)

    vertical name: :messages, scroll: :end, scrollbar: true, grow: 1, title: "Mika", border: :round, fg: :muted do
      state.messages.each do |who, text|
        label [[who, { bold: true, fg: who.downcase.to_sym }], "  #{text}"]
      end
    end
    label state.waiting.positive? ? "Mika is typing…" : "", dim: true
    vertical border: :round, fg: :you do
      input(:draft, multiline: true, height: 2, history: state.sent, placeholder: "Say something") do |text|
        send_message(text)
      end
    end
    label footer, wrap: :ellipsis, dim: true
  end
end

Chat.run(mouse: true) if $PROGRAM_NAME == __FILE__
