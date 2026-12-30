# frozen_string_literal: true

require_relative "canvas"

module Kudamono
  # Turns the canvases of one run into the bytes that show them, remembering what
  # the terminal shows.
  class Painter
    # Synchronized output: the terminal shows the paint at once, without flicker.
    BEGIN_SYNC = "\e[?2026h"
    END_SYNC = "\e[?2026l"
    # An inline paint moves relative to where the cursor is, so a character that a
    # terminal draws wider than expected must not wrap.
    NO_WRAP = "\e[?7l"
    WRAP = "\e[?7h"

    def initialize(inline:, colours:, underlines: false)
      @inline = inline
      # How the styles are written.
      @looks = { colours: colours, underlines: underlines }
      @last = @screen = nil
    end

    def painted? = !@last.nil?

    # The terminal may show anything, so the next paint is of everything.
    def forget
      @last = nil
    end

    # Nothing if nothing changed. `mode` goes before the first paint, also the
    # first after `forget`. Inline, the rows `said` are printed above the region.
    def paint(canvas, screen, mode, said = [])
      body = @inline ? inline(canvas, screen, said) : canvas.diff(previous(canvas, screen), **@looks)
      prefix = mode unless @last
      @last = canvas
      @screen = screen
      body.empty? ? body : "#{prefix}#{synchronized(body)}"
    end

    # For an inline app that has quit: the rows `said`, in place of the region.
    def print_above(said, screen)
      said.empty? ? "" : synchronized("#{to_region(screen)}#{lines(said)}")
    end

    private

    # The canvas to compare with; none if all has to be painted.
    def previous(canvas, screen)
      @last if @last && screen == @screen && canvas.width == @last.width && canvas.height == @last.height
    end

    # The region starts at the cursor's row, which is all that is known of where it is.
    def inline(canvas, screen, said)
      shown = previous(canvas, screen) if said.empty?
      cells = canvas.diff(shown, relative: true, **@looks)
      return cells.empty? ? cells : "#{NO_WRAP}#{cells}#{WRAP}" if shown

      "#{to_region(screen)}#{lines(said)}#{room(canvas.height)}#{NO_WRAP}#{cells}#{WRAP}"
    end

    def synchronized(body) = "#{BEGIN_SYNC}#{body}#{END_SYNC}"

    # Goes to where the region starts and erases from there down.
    def to_region(screen) = "\e[0m#{fresh_row(screen) unless @last}\r\e[J"

    # A line feed after each, as only that scrolls at the bottom of the screen.
    def lines(rows) = rows.empty? ? "" : "#{NO_WRAP}#{rows.map { |row| "#{row}\r\n" }.join}#{WRAP}"

    # Leaves unfinished text above the region, without asking where the cursor is:
    # a screenful of spaces wraps to the next row from any column but the first.
    def fresh_row(screen) = " " * screen.width

    # Scrolls, if need be, until the region fits below the cursor.
    def room(height) = height > 1 ? "#{"\r\n" * (height - 1)}\e[#{height - 1}A" : ""
  end
end
