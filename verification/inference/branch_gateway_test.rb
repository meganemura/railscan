# frozen_string_literal: true
require "minitest/autorun"
require "parser/current"
require "rbs"
require_relative "exit_gateway"
require_relative "branch_gateway"

class BranchGatewayTest < Minitest::Test
  include ExitGateway
  include BranchGateway
  Coverage = Struct.new(:paths) do
    def check(*)
      {observed:paths}
    end
  end

  def setup
    @table = GatewayBoot::Table.new
    @table[["::Api",:emit]] = "(*untyped) -> ::String"
    @table.coverage = Coverage.new({"Parent"=>[],"Child"=>[]})
    @old = Thread.current[:gateway_parameters]
    Thread.current[:gateway_parameters] = {"Parent"=>{"emit"=>["rest"]},"Child"=>{"emit"=>["rest"]}}
  end

  def teardown
    Thread.current[:gateway_parameters] = @old
  end

  def checked(code)
    parser = Parser::CurrentRuby.new(Class.new(Parser::Builders::Default).new)
    parser.builder.class.emit_kwargs = true
    buffer = Parser::Source::Buffer.new("(probe)",source:code)
    branch_join(parser.parse(buffer)) do |leaf|
      keyword_join(leaf,@table,"::Parent") { |_,_,_,type,_| {result:type} }
    end
  end

  def test_missing_else
    assert_equal "::String | nil",checked("emit(x: 1) if ready")[:result]
    assert_equal "::String | bool | nil",checked("if ready; emit(x: 1); elsif later; false; end")[:result]
  end

  def test_prefix
    old = ENV["REST_PREFIX"]
    ENV["REST_PREFIX"] = "1"
    assert_equal "::String | nil",checked("emit(path, x: 1) if ready")[:result]
    assert_nil checked("emit(*xs, x: 1) if ready")
    assert_nil checked("emit(path, **options) if ready")
  ensure
    ENV["REST_PREFIX"] = old
  end

  def test_incomplete_or_changed
    ["if ready; emit(x: 1); else; unknown; end","emit(**options) if ready","emit(x: 1) { next } if ready"].each do |code|
      assert_nil checked(code)
    end
    Thread.current[:gateway_parameters]["Child"]["emit"] = ["keyrest"]
    assert_nil checked("emit(x: 1) if ready")
    Thread.current[:gateway_parameters].delete("Child")
    assert_nil checked("emit(x: 1) if ready")
  end
end
