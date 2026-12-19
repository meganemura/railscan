# frozen_string_literal: true
require_relative "identity_edge"
require "minitest/autorun"

class IdentityEdgeTest < Minitest::Test
  Row = Data.define(:owner,:path,:name,:line,:body,:returns,:built,:singleton)
  Edge = Data.define(:name,:line,:receiver,:reached,:kind,:arguments,:keywords,:spread)
  ROW = Row.new("::Shelf","shelf.rb","put",2,"untyped",[],false,false)
  EDGE = Edge.new("store",3,nil,["::Shelf#store"],"typed",[["send","::Item"]],{},nil)
  SOURCE = <<~APP
    class Shelf
      def put(x)
        store(build(x))
      end
      private def store(item)
        @last = item
      end
    end
  APP

  def test_return_relation
    ["item","@last = item"].each do |expr|
      source = SOURCE.sub("@last = item",expr)
      assert_equal "::Item", IdentityEdge.project(source,[ROW],[EDGE]).fetch(ROW).fetch(:result)
    end
  end

  def test_withdrawal
    ["@last ||= item","item = nil; @last = item","@last = item || false","@last = other","raise"].each do |expr|
      assert_empty IdentityEdge.project(SOURCE.sub("@last = item",expr),[ROW],[EDGE])
    end
    [[],[EDGE,EDGE],[EDGE.with(kind:"error",reached:[])],[EDGE.with(reached:["::Child#store"])],
     [EDGE.with(arguments:[["lvar","untyped"]])],[EDGE.with(spread:"splat")]].each do |edges|
      assert_empty IdentityEdge.project(SOURCE,[ROW],edges)
    end
  end
end
