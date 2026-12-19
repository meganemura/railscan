# frozen_string_literal: true
require "minitest/autorun"
require_relative "branch_positions"

class BranchPositionsTest < Minitest::Test
  def setup
    @boot = "b"*64
    sha = "a"*64
    path = "app/controllers/t.rb"
    key = ["::T",false,"perform"]
    site = [7,8]
    entry = {"owner"=>"::T","singleton"=>false,"name"=>"perform","params"=>[{}],"site"=>site,"path"=>path,"sha"=>sha,"checked"=>true}
    @syntax = [{"path"=>path,"line"=>7,"definition"=>"perform","barriers"=>[],"file_sha"=>sha}]
    @lexical = {"facts"=>@boot,"rows"=>[entry],"checked"=>{path=>sha}}
    fields = ["input",nil].map.with_index { |param,i| {"param"=>param,"index"=>i,"typed"=>false,"status"=>"outside_slice"} }
    slots = fields.map.with_index do |f,i|
      {"index"=>i,"match"=>[key,f["param"],f["status"],"matched"],
       "id"=>JSON.generate([["::T","instance","perform"],path,sha,site,i])}
    end
    @ledger = {"facts"=>@boot,"methods"=>[{"key"=>key,"fields"=>fields,"location"=>[path,7,sha],"binding"=>"matched"}],
      "source"=>slots,"summary"=>{"derived"=>0,"slots"=>2}}
  end

  def counts
    BranchPositions.join(@ledger,@syntax,@lexical,@boot).fetch(:groups)
  end

  def test_intersection
    assert_equal({"input"=>1,"needs_dispatch"=>1},counts)
    @ledger["methods"].first["fields"].last["typed"] = true
    @ledger["summary"]["derived"] = 1
    assert_equal({"input"=>1,"already_typed"=>1},counts)
    @syntax.first["file_sha"] = "x"*64
    assert_equal({"input"=>1,"stale_source"=>1},counts)
    @syntax << @syntax.first
    assert_equal({"input"=>1,"other_or_ambiguous"=>1},counts)
  end

  def test_mismatches
    @ledger["summary"]["slots"] = 1
    assert_raises(RuntimeError) { counts }
    @ledger["summary"]["slots"] = 2
    @ledger["source"].last["id"] = "[]"
    assert_raises(RuntimeError) { counts }
    @ledger["facts"] = "c"*64
    assert_equal "wrong boot",assert_raises(RuntimeError) { counts }.message
  end
end
