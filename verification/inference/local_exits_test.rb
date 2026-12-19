# frozen_string_literal: true

require "minitest/autorun"
require "prism"
require_relative "local_exits"

class LocalExitsTest < Minitest::Test
  def check(body, args = "x")
    source = "def run(#{args}); #{body}; end"
    node = Prism.parse(source).value.statements.body.first
    frame = Inference::StringExits.new(source, "fixture.rb").frame(node)
    Inference::LocalExits.new.solve(frame)
  end

  def test_branch_join_and_loop
    ['v = "a"; v << x if x; v', 'if x; v = "a"; else; v = "b"; end; v',
     'v = "a"; while x; v = "b"; x = false; end; v'].each do |body|
      answer = check(body)
      assert answer.settled?, body
      assert_equal Set["::String"], answer.values
    end
    assert_equal Set["::String", "false"], check('v = "a"; v = false if x; v').values
  end

  def test_unknown_origins
    ['v = "a" if x; v', 'v = 1; v = x if x; v', 'v = 1; v = f if x; v',
     'v = 1; x.each { v = false }; v', 'v = 1; begin; f; rescue; v = false; end; v',
     'v = 1; return x if x; v'].each do |body|
      refute check(body)&.settled?, body
    end
    refute check('x', 'x = 1')&.settled?
  end
end
