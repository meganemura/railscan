# frozen_string_literal: true

require "minitest/autorun"
require_relative "projection_network"

class ProjectionNetworkTest < Minitest::Test
  N = Inference::ProjectionNetwork

  def test_shared_and_local_frame_changes
    targets = [["A#write", "a"], ["B#write", "b"]]
    facts = Inference::DispatchGraph::Evidence.new(targets, true, true)
    call = { name: :write, offset: 5, slots: [nil, 0] }
    contexts = %w[::String false untyped].each_with_index.map do |type, i|
      N::Context.new(i, ["C#wrap#{i}", "w#{i}"], call, targets.map { [_1, 1] }, facts, targets, [type])
    end
    stable = targets + contexts.map(&:caller)
    network = N.new(contexts, stable_frames: stable)
    read = lambda do
      assert network.verify!
      contexts.map { network.result(_1.id) }
    end
    assert_equal ["::String", "false", nil], read.call
    assert_equal 2, network.update(contexts.first.caller => false).size
    assert_equal [nil, "false", nil], read.call
    assert_equal 4, network.update(targets.first => false).size
    assert_equal [nil, nil, nil], read.call
    assert_empty network.update(targets.first => :unknown)
    network.update(contexts.first.caller => true)
    assert_equal [nil, nil, nil], read.call
    assert_raises(KeyError) { network.update(targets.first => true, ["A#write", "other"] => true) }
    assert_equal [nil, nil, nil], read.call
    network.update(targets.first => true)
    assert_equal ["::String", "false", nil], read.call
    assert_nil N.new(contexts).result(0)
  end
end
