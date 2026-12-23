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

    def initialize(inline:, colours:)
      @inline = inline
      @colours = colours
      @last = @screen = nil
    end

    def painted? = !@last.nil?

    # The terminal may show anything, so the next paint is of everything.
    def forget
      @last = nil
    end

    # Nothing if nothing changed. `mode` goes before the first paint, also the
    # first after `forget`.
    def paint(canvas, screen, mode)
      body = @inline ? inline(canvas, screen) : canvas.diff(previous(canvas, screen), colours: @colours)
      prefix = mode unless @last
      @last = canvas
      @screen = screen
      body.empty? ? body : "#{prefix}#{BEGIN_SYNC}#{body}#{END_SYNC}"
    end

    private

    # The canvas to compare with; none if all has to be painted.
    def previous(canvas, screen)
      @last if @last && screen == @screen && canvas.width == @last.width && canvas.height == @last.height
    end

    # The region starts at the cursor's row, which is all that is known of where it is.
    def inline(canvas, screen)
      shown = previous(canvas, screen)
      cells = canvas.diff(shown, colours: @colours, relative: true)
      return cells.empty? ? cells : "#{NO_WRAP}#{cells}#{WRAP}" if shown

      "\e[0m#{fresh_row(screen) unless @last}\r\e[J#{room(canvas.height)}#{NO_WRAP}#{cells}#{WRAP}"
    end

    # Leaves unfinished text above the region, without asking where the cursor is:
    # a screenful of spaces wraps to the next row from any column but the first.
    def fresh_row(screen) = " " * screen.width

    # Scrolls, if need be, until the region fits below the cursor.
    def room(height) = height > 1 ? "#{"\r\n" * (height - 1)}\e[#{height - 1}A" : ""
  end
end
