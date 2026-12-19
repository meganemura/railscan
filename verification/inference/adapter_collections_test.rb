# frozen_string_literal: true
require_relative "adapter_collections"
require "minitest/autorun"
class AdapterCollectionsTest < Minitest::Test
  def key(s,null:false)
    tree = Prism.parse(s).value
    call = tree.breadth_first_search { |n| Prism::CallNode === n && n.name==:put }
    models = [{"name"=>"Item","table"=>"items","attributes"=>[{"name"=>"uid","reads"=>"::String","null"=>null}]}]
    AdapterCollections.key(tree,call,models)
  end
  def test_keys
    assert_equal :each,key('["a"].each { |k| put k }').first
    assert_nil key('["a",1].each { |k| put k }')
    assert_equal :fixture,key('setup { k=items(:a).uid; put k }').first
    assert_nil key('setup { k=items(:a).uid; put k }',null:true)
    assert_nil key('setup { k=items(:a).uid; k=nil; put k }')
    assert_nil key('setup { k=items(:a).other; put k }')
  end
end
