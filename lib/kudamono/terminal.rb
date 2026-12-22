# frozen_string_literal: true

require "io/console"
require "io/wait"
require_relative "error"
require_relative "width"

module Kudamono
  # The only object that touches the TTY.
  class Terminal
    # Save title, alternate screen, hide cursor; and the reverse.
    ENTER = "\e[22;0t\e[?1049h\e[?25l"
    LEAVE = "\e[0m\e[?25h\e[?1049l\e[23;0t"
    FALLBACK_SIZE = [80, 24].freeze

    def initialize(input: $stdin, output: $stdout)
      @input = input
      @output = output
    end

    def open
      unless @input.tty? && @output.tty?
        raise Error, "Kudamono needs an interactive terminal; stdin and stdout must be a TTY"
      end

      @input.raw do
        write(ENTER)
        yield
      ensure
        restore
      end
    end

    def size
      rows, columns = @output.winsize
      columns.positive? && rows.positive? ? [columns, rows] : FALLBACK_SIZE
    end

    # Bytes that arrived, nil after `timeout` seconds without any, or :eof.
    def read(timeout)
      return unless @input.wait_readable(timeout)

      bytes = @input.read_nonblock(4096, exception: false)
      return :eof if bytes.nil?

      bytes unless bytes == :wait_readable
    rescue EOFError, Errno::EIO
      :eof
    end

    def write(data)
      @output.write(data)
      @output.flush
    end

    def title=(title)
      write("\e]0;#{Width.clean(title).tr("\n", " ")}\a")
    end

    private

    def restore
      write(LEAVE)
    rescue IOError, SystemCallError
      # The terminal is gone, so there is nothing left to restore.
    end
  end
end
