# frozen_string_literal: true

require_relative "kudamono/version"
require_relative "kudamono/error"
require_relative "kudamono/width"
require_relative "kudamono/motion"
require_relative "kudamono/style"
require_relative "kudamono/theme"
require_relative "kudamono/ansi"
require_relative "kudamono/rect"
require_relative "kudamono/canvas"
require_relative "kudamono/keys"
require_relative "kudamono/sequence"
require_relative "kudamono/painter"
require_relative "kudamono/terminal"
require_relative "kudamono/state"
require_relative "kudamono/field"
%w[
  node label layout vertical scrolled scroll_state scrolling_vertical horizontal scroll_columns scrolling_horizontal
  grid overlay focusable
  input_history input_selection input input_rows multiline_input button drawing
].each do |widget|
  require_relative "kudamono/widgets/#{widget}"
end
require_relative "kudamono/context"
require_relative "kudamono/watcher"
require_relative "kudamono/dsl"
require_relative "kudamono/runtime"
require_relative "kudamono/app"
