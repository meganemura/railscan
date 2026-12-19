# frozen_string_literal: true
require "minitest/autorun"
require_relative "relation_cases"
require_relative "relation_exits"

class RelationExitsTest < Minitest::Test
  def setup
    @path = File.expand_path("relation_cases.rb",__dir__)
    @source = File.read(@path)
    @probes = {"Topic.enabled.order(:id)"=>Topic.enabled.order(:id),
               "Topic.enabled.ordered"=>Topic.enabled.ordered}
  end

  def solve(source = @source)
    RelationExits.solve(source,[Topic,Alert],@probes,@path)
  end

  def test_facts
    evidence = solve
    assert_equal "::Topic",evidence.fetch(:ranked).fetch(:normal)
    assert_equal "::Alert",evidence.fetch(:issue).fetch(:normal)
    assert_equal "::Topic",evidence.fetch(:issue).fetch(:element)
    @probes.delete("Topic.enabled.ordered")
    assert_equal [:ranked],solve.keys
    @probes.clear
    assert_empty solve
  end

  def test_control
    ["break 1","return 1","t.score","t = 1; t"].each do |expr|
      refute solve(@source.sub("      t\n", "      #{expr}\n")).key?(:ranked)
    end
    refute solve(@source.sub("counts[t.id].to_i","(t = nil)")).key?(:ranked)
    refute solve(@source.sub("      nil\n", "      0\n")).key?(:insert_missing)
    refute solve(@source.sub("create!(topic_id: t.id, reason: reason)","create!([{topic_id: 1}])")).key?(:insert_missing)
    refute solve(@source.sub("find_or_create_by!","external")).key?(:issue)
  end

  def test_dispatch
    probe = @probes.fetch("Topic.enabled.ordered")
    def probe.filter_map(*) = []
    refute solve.key?(:issue)
    assert solve.key?(:ranked)
  end
end
