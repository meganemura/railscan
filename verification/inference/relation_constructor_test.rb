# frozen_string_literal: true
require "minitest/autorun"
require_relative "relation_cases"
require_relative "relation_constructor"

class Draft < ActiveRecord::Base
  self.table_name = "alerts"
end

class RelationConstructorTest < Minitest::Test
  def test_relation
    source = "class Draft < ActiveRecord::Base\n" + ConstructorCase::METHODS + "end\n"
    path = "draft.rb"
    Object.class_eval(source,path,1)
    probes = {"Topic.enabled.ordered"=>Topic.enabled.ordered}
    solve = ->(code) { RelationExits.solve(code,[Draft],probes,path,constructor:RelationConstructor) }
    proof = solve.call(source).fetch(:assemble)
    assert_equal "::Draft",proof[:normal]
    assert_equal "::Topic",proof[:element]
    Topic.delete_all
    assert_nil Draft.preview("x")
    Topic.create!(enabled:true)
    assert_instance_of Draft,Draft.preview("x")
    assert_equal "x",Draft.preview("x").reason
    ["return nil if text; self", "text", "self if text"].each do |expr|
      assert_empty solve.call(source.sub("  self\n","  #{expr}\n"))
    end
    assert_empty solve.call(source.sub("prepare(text)\n  end","prepare(text) if text\n  end"))
    assert_empty solve.call(source.sub("new(topic_id:", "other(topic_id:"))
    assert_empty RelationExits.solve(source,[Draft],{},path,constructor:RelationConstructor)
  end
end
