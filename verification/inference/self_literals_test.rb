# frozen_string_literal: true
require_relative "self_literals"
require "minitest/autorun"
class SelfLiteralsTest < Minitest::Test
  def run_case(expr,decl="::M#work")
    tree = Prism.parse("def work(tag); end\n#{expr}").value
    fn,node = tree.statements.body
    key = ["work",{"line"=>2,"column"=>0},{"line"=>2,"column"=>expr.length}]
    call = {"receiver_type"=>"self","method_decls"=>[decl],"kind"=>"typed","return_type"=>"::String"}
    index = {"f"=>{key=>[call]}}
    SelfLiterals.calls(tree,fn,"f","M",[index,index])
  end
  def test_boundary
    assert_equal "x",run_case("work :x").first.last
    assert_nil run_case("work nil")
    assert_nil run_case("work input")
    assert_nil run_case("work :x","::Other#work")
    assert_nil run_case("other.work :x")
  end
end
