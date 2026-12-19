# frozen_string_literal: true
require_relative "tx_normal"
require "minitest/autorun"
class TxNormalTest < Minitest::Test
  def solve(body,known:true,poly:false,readers:{},conflict:false)
    src = "class Batch; def apply(flag); transaction { #{body} }; end; end"
    targets = %w[ActiveRecord::Transactions#transaction ActiveRecord::Relation#delete_all Kernel#raise Array#each Batch::ActiveRecord_Relation#to_a]
    rows = targets.map { |target| {line:1,name:target.split("#").last,kind:"typed",reached:["::#{target}"]} }
    contracts = known ? {"::ActiveRecord::Relation#delete_all"=>"::Integer"} : {}
    contracts["::Batch::ActiveRecord_Relation#to_a"] = "::Array[::Batch]" if known
    contracts[:readers] = readers
    rows << {line:1,name:"date",kind:(conflict ? "typed" : "untyped"),reached:(conflict ? ["::Other#date"] : [])}
    TxNormal.analyze(src,"Batch",rows,contracts,"fixture",polymorphic:poly).dig(:apply,:normal)
  end
  def test_normal_and_unknown
    assert_equal ["::Integer","nil","false"],solve("next false if flag; rows.delete_all")
    assert_equal ["::Integer","nil"],solve("raise ActiveRecord::Rollback if flag; rows.delete_all")
    assert_nil solve("next flag if flag; rows.delete_all")
    assert_equal ["::Integer","nil","Result"],solve("next flag if flag; rows.delete_all",poly:true)
    assert_nil solve("flag = 1; next flag if flag; rows.delete_all",poly:true)
    assert_nil solve("next other if flag; rows.delete_all",poly:true)
    assert_nil solve("break :stop if flag; rows.delete_all")
    assert_nil solve("return flag if flag; rows.delete_all")
    assert_nil solve("rows.delete_all",known:false)
    assert_nil solve("rows.map { return flag }.delete_all")
    assert_nil solve("rows&.delete_all")
  end
  def test_scoped_exits
    assert_equal ["::Integer","nil"],solve("[1].each { next :a }; rows.delete_all")
    assert_equal ["::Integer","nil"],solve("[1].each { break :b }; rows.delete_all")
    assert_equal ["::Integer","nil","::String"],solve('[1].each { return "ok" if flag }; rows.delete_all')
    assert_nil solve("[1].each { return flag }; rows.delete_all")
    assert_nil solve("[1].each { flag = 3 }; next flag if flag; rows.delete_all",poly:true)
    assert_nil solve("[1].each { begin; next; ensure; return flag; end }; rows.delete_all")
  end
  def test_terminal
    assert_equal ["::Array[::Integer]","nil","::Symbol"],solve("[1].each { break :done if flag }")
    assert_equal ["::Array[::String]","nil"],solve('["x"].each { next 1 }')
    assert_nil solve("[1].each { break flag }")
    assert_nil solve("[flag].each { next 1 }")
  end
  def test_join
    expr = "m = flag ? Batch.all.to_a : []; m.each { next if it }"
    assert_equal ["::Array[::Batch]","nil"],solve(expr)
    assert_nil solve(expr,known:false)
    assert_nil solve(expr.sub("[]","[1]"))
    assert_nil solve(expr.sub("next if it","m.push(1)"))
    assert_nil solve(expr.sub("m.each","m = []; m.each"))
    assert_nil solve(expr.sub("to_a","to_a { return flag }"))
    assert_nil solve(expr.sub("m.each","flag.each"))
  end
  def test_yielded
    base = "m = flag ? Batch.all.to_a : []; m.each "
    expected = ["::Array[::Batch]","nil","::Batch"]
    assert_equal expected,solve(base+"{ break it }")
    assert_equal expected,solve(base+"{ |row| return row }")
    assert_nil solve(base+"{ |row| return flag }")
    assert_nil solve(base+"{ |x,y| break x }")
    assert_nil solve(base+"{ |row| row = 1; return row }")
  end
  def test_projected
    text = <<~RBS
      class ::Batch
        def date: () -> ::Date?
        def code: () -> untyped
      end
      interface ::Batch::_Unsaved
        def code: () -> ::String
      end
    RBS
    readers = TxNormal.projections(text,"::Batch")
    assert_equal ["::Batch#date"],readers.keys
    assert_equal "::Date?",readers.values.first[:type]
    base = "m = flag ? Batch.all.to_a : []; m.each "
    assert_equal ["::Array[::Batch]","nil","::Date"],solve(base+"{ break it.date }",readers:)
    assert_nil solve(base+"{ break it.code }",readers:)
    assert_nil solve(base+"{ |x| break flag.date }",readers:)
    assert_nil solve(base+"{ break it.date }")
    assert_nil solve(base+"{ break it.date }",readers:,conflict:true)
  end
  def test_field
    text = <<~RUBY
      class Batch
        def change
          transaction { rows.delete_all }
        end
        def store
          @x = change
        end
        def read
          @x
        end
      end
    RUBY
    rows = [[3,"::ActiveRecord::Transactions#transaction"],[3,"::ActiveRecord::Relation#delete_all"],
      [6,"::Batch#change"]].map { |line,t| {line:,name:t.split("#").last,kind:"typed",reached:[t]} }
    derive = ->(src) { TxNormal.analyze(src,"Batch",rows,{"::ActiveRecord::Relation#delete_all"=>"::Integer"},"boot") }
    assert_equal 3,derive.call(text).dig(:read,:round)
    ["@x = raw","@x ||= raw","@x, y = raw","instance_variable_set(:@x,raw)","attr_writer :x"].each do |write|
      refute derive.call(text.sub("def read","def replace(raw); #{write}; end; def read")).key?(:read)
    end
  end
  def test_identity_not_storage
    src = "class Batch; def set(x); @v = x; end; def get; @v; end; end"
    proof = TxNormal.analyze(src,"Batch",[],{},"boot",identity:true)
    assert_equal ["Result"],proof.dig(:set,:normal)
    assert_equal :x,proof.dig(:set,:parameter)
    refute proof.key?(:get)
    refute TxNormal.analyze(src.sub("@v = x","x = 1; @v = x"),"Batch",[],{},"boot",identity:true).key?(:set)
  end
  def test_post
    source = <<~RUBY
      class Batch
        def put(x); @p = x; end
        def read; @p; end
        def after(x)
          put(x)
          read
        end
      end
    RUBY
    rows = [[5,"put"],[6,"read"]].map { |line,name| {line:,name:,kind:"typed",reached:["::Batch##{name}"]} }
    solve_post = ->(text) { TxNormal.analyze(text,"Batch",rows,{},"boot",identity:true,post:true) }
    proof = solve_post.call(source)
    assert_equal :x,proof.dig(:after,:parameter)
    assert_nil proof[:read]
    assert_nil solve_post.call(source.sub("put(x)\n","put(x); unknown\n"))[:after]
    assert_nil solve_post.call(source.sub("read; @p","read; @other"))[:after]
    assert_nil solve_post.call(source.sub("put(x)\n","other.put(x)\n"))[:after]
    assert_nil solve_post.call(source.sub("put(x)\n","put(x) if x\n"))[:after]
  end
end
