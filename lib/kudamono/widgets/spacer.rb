# frozen_string_literal: true

require_relative "node"

module Kudamono
  module Widgets
    # Empty space that takes what others leave.
    class Spacer < Node
      def initialize(grow: 1, **options) = super
    end
  end
end
