# frozen_string_literal: true

require "kudamono"

# Just enough of a terminal to tell what the bytes of an app leave on the screen:
# printing with a pending wrap, CR, LF with scrolling, cursor moves and erasing.
class ScreenEmulator
  TOKEN = /\e\[[0-?]{0,64}[ -\/]{0,8}[@-~]|\e\][^\a\e]*(?:\a|\e\\)|\e.|[\r\n\a]|[^\e\r\n\a]+/m

  attr_reader :row, :column, :scrollback

  def initialize(width, height)
    @width = width
    @height = height
    @rows = Array.new(height) { blank }
    @scrollback = []
    @row = @column = 0
    @pending = false
    @autowrap = true
  end

  def feed(data)
    data.scan(TOKEN) do |token|
      case token
      when "\r" then move(@row, 0)
      when "\n" then line_feed
      when /\A\e\[([0-?]{0,64})([@-~])\z/ then control($1, $2)
      when /\A[\e\a]/ then nil
      else Kudamono::Width.clusters(token) { |cluster| put(cluster) }
      end
    end
    self
  end

  # The visible rows, without trailing blanks and blank rows at the end.
  def lines = @rows.map { |row| row.join.rstrip }.reverse.drop_while(&:empty?).reverse

  # Everything that was ever on the screen.
  def history = @scrollback + lines

  private

  def blank = Array.new(@width, " ")

  def move(row, column)
    @row = row.clamp(0, @height - 1)
    @column = column.clamp(0, @width - 1)
    @pending = false
  end

  def line_feed
    return move(@row + 1, @column) if @row < @height - 1

    @scrollback << @rows.shift.join.rstrip
    @rows << blank
    @pending = false
  end

  def control(params, final)
    if params.start_with?("?")
      @autowrap = final == "h" if params == "?7"
      return
    end

    number = [params.to_i, 1].max
    case final
    when "A" then move(@row - number, @column)
    when "B" then move(@row + number, @column)
    when "C" then move(@row, @column + number)
    when "H" then move(*params.split(";").map { |n| n.to_i - 1 }.then { |r, c| [r.to_i, c.to_i] })
    when "J" then erase(params)
    when "K" then @rows[@row].fill(" ", @column)
    end
  end

  def erase(params)
    return @rows.each { |row| row.fill(" ") } if params == "2"

    @rows[@row].fill(" ", @column)
    @rows.drop(@row + 1).each { |row| row.fill(" ") }
  end

  def put(cluster)
    size = Kudamono::Width.of_cluster(cluster)
    wrap if @autowrap && (@pending || @column + size > @width)
    @rows[@row][@column] = cluster
    @rows[@row][@column + 1] = "" if size == 2 && @column + 1 < @width
    @pending = @column + size >= @width
    @column = [@column + size, @width - 1].min
  end

  def wrap
    @column = 0
    @pending = false
    line_feed
  end
end
