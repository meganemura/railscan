# frozen_string_literal: true
require_relative "fallback_storage"
require "minitest/autorun"

class FallbackStorageTest < Minitest::Test
  SOURCE = <<~SRC
    class Failure < StandardError
      attr_reader :code, :detail
      class << self
        def issue(s=nil)
          new :bad, s || "fallback"
        end
      end
      def initialize(code, description=nil)
        @code = code.to_sym
        @detail = description
        super(description)
      end
    end
  SRC

  def solve(s,domain="?::String? s")
    tree = Prism.parse(s)
    assert tree.success?
    FallbackStorage.route(tree.value.statements.body.first,{"issue"=>domain})
  end

  def test_retraction
    assert_equal "detail",solve(SOURCE)[:reader]
    assert_nil solve(SOURCE,"?untyped s")
    assert_nil solve(SOURCE.sub("super(description)","@detail = 1"))
    assert_nil solve(SOURCE.sub("s ||","s &&"))
    assert_nil solve(SOURCE.sub("description=nil","description=1"))
    assert_nil solve(SOURCE.sub("super(description)","new(:x)"))
  end
end
