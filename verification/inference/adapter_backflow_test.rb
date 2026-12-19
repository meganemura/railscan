# frozen_string_literal: true
require_relative "adapter_backflow"
require "minitest/autorun"

class AdapterBackflowTest < Minitest::Test
  def test_dual_span
    call = Prism.parse("a.run(nil) do\n  true\nend").value.statements.body.first
    row = {"kind"=>"typed","method_decls"=>["::A#run"],"receiver_type"=>"::A","return_type"=>"untyped"}
    start = {"line"=>1,"column"=>0}
    short = ["run",start,{"line"=>1,"column"=>10}]
    long = ["run",start,{"line"=>3,"column"=>3}]
    a = {short=>[row]}
    b = {long=>[row]}
    verify = ->(x,y) { AdapterBackflow.dispatch(call,"f",[{"f"=>x},{"f"=>y}]) }
    assert_equal [short,long],verify.call(a,b)[:keys]
    assert_nil verify.call(a,b.merge(a))
    assert_nil verify.call(a,b.merge(short=>[{"kind"=>"error"}]))
    assert_nil verify.call(a,{long=>[row,row]})
    assert_nil verify.call(a,{long=>[row.merge("method_decls"=>["::B#run"])]})
    assert_nil verify.call(a,{})
  end
end
