# frozen_string_literal: true

require "test_helper"
require "kudamono/testing"

class AppTestCase < Test::Unit::TestCase
  private

  def start(app = nil, width: 20, height: 5, &block)
    Kudamono::Testing.start(app || Kudamono.app(&block), width: width, height: height)
  end
end
