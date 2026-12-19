# frozen_string_literal: true

require "minitest/autorun"
require_relative "projection_calls"

class ProjectionCallsTest < Minitest::Test
  P = Inference::ProjectionCalls
  G = Inference::DispatchGraph

  def extract(body)
    P.forwarding(Prism.parse("def assign(v); #{body}; end").value.statements.body.first)
  end

  def test_contexts
    call = extract("set_header KEY, v")
    assert_equal [nil, 0], call[:slots]
    a = ["Response#set_header", "a"]
    b = ["Env#set_header", "b"]
    targets = [a, b]
    facts = G::Evidence.new(targets, true, true)
    frames = [["Wrapper#assign", "c"], a, b]
    run = lambda do |input, rows = [[a, 1], [b, 1]], evidence = facts, domain = targets, stable = frames|
      P.solve(["Wrapper#assign", "c"], call, rows, evidence, domain, [input], stable_frames: stable)
    end
    %w[::String nil false ::Integer].each { |v| assert_equal v, run.call(v).result }
    frames.each do |frame|
      missing = run.call("true", [[a, 1], [b, 1]], facts, targets, frames - [frame])
      assert_nil missing.result
      assert_includes missing.checked.gaps, [:frame, frame]
    end
    assert_nil run.call("untyped").result
    assert_nil run.call("true", [[a, 1]]).result
    assert_nil run.call("true", [[a, 1], [b, 0]]).result
    assert_nil run.call("true", [[a, 1]], facts.with(targets: [a])).result
    assert_nil run.call("true", [[a, 1], [b, 1]], facts.with(stable: false)).result
    assert_nil run.call("true", [[a, 1], [b, 1]], facts, nil).result
  end

  def test_mutations_reordering_and_implicit_calls
    ["set_header((v = 1), v)", "set_header(*v)", "x.set_header(KEY, v)",
     "set_header(KEY, v) { break 1 }", "self&.set_header(KEY, v)",
     "set_header(KEY, v.to_s)", "set_header(KEY, v: v)"].each do |body|
      assert_nil extract(body), body
    end
  end
end
