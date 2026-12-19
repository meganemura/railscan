# frozen_string_literal: true
require "minitest/autorun"
require_relative "compose_records"

class ComposeRecordsTest < Minitest::Test
  def test_dependency_chain
    dependencies = ComposeRecords.dependencies(ComposeRecords::CLIENT)
    assert_equal ["label"], dependencies.fetch("labels")
    assert_equal ["labels"], dependencies.fetch("widths")
    assert_equal ["names"], dependencies.fetch("label")
    fixture = Module.new
    fixture.module_eval(ComposeRecords::ROW + ComposeRecords::BUFFER + ComposeRecords::CLIENT)
    report = fixture::Report.new
    assert_equal [nil, "one"], report.names
    assert_equal [nil, 2], report.counts
    assert_equal ["ONE","ONE"], report.labels
    assert_equal [3,3], report.widths
    assert_equal 3, report.total
  end

  def test_external_origin
    before = "def labels: () -> ::Array[untyped]"
    deps = {"labels"=>["label"]}
    bodies = {"labels"=>"::Array[::String]", "label"=>"untyped"}
    assert_equal before, ComposeRecords.update(before,bodies,deps)
    bodies["label"] = "::String"
    assert_equal "def labels: () -> ::Array[::String]", ComposeRecords.update(before,bodies,deps)
    bodies["labels"] = "::Integer"
    assert_equal before, ComposeRecords.update(before,bodies,deps)
  end
end

require_relative "map_contract"

class MapContractTest < Minitest::Test
  def test_map_contracts
    oracle = MapContract.new
    src = ComposeRecords::CLIENT
    results = {"label"=>"::String","labels"=>"::Array[::String]"}
    proof = oracle.derive(src,results)
    assert_equal "::Array[::String]",proof.fetch("labels").fetch(:type)
    assert_equal "::Array[::Integer]",proof.fetch("widths").fetch(:type)
    assert_equal 4, proof.fetch("labels").fetch(:overloads).size
    assert_empty oracle.derive(src,{"label"=>"untyped","labels"=>"::Array[untyped]"})
    %w[s.unknown s.gsub s.upcase! other.upcase].each do |expression|
      refute oracle.derive(src.sub("s.upcase",expression),results).key?("labels")
    end
    refute oracle.derive(src.sub("label, label","label, count"),results).key?("labels")
    refute oracle.derive(src.sub("s.upcase","s.upcase; nil"),results).key?("labels")
  end
end

class MapDispatchTest < Minitest::Test
  def test_selectors
    oracle = MapContract.new
    src = ComposeRecords::CLIENT.sub("{ |s| s.upcase }","{ _1.upcase }").sub("map { |word| word.size }","map(&:size)")
    rows = oracle.derive(src,{"label"=>"::String","labels"=>"::Array[::String]"})
    numbered,symbol = rows.fetch("labels"),rows.fetch("widths")
    assert_equal :symbol,symbol[:syntax]
    assert_equal :numbered,numbered[:syntax]
    map = {line:numbered[:line],name:"map",kind:"typed",reached:["::Array#map"]}
    send = {line:numbered[:send_line],name:"upcase",kind:"typed",reached:["::String#upcase"]}
    assert oracle.supported?(numbered,[map,send],0)
    refute oracle.supported?(numbered,[map],0)
    refute oracle.supported?(numbered,[map,send,send],0)
    refute oracle.supported?(numbered,[map,send.merge(reached:["::Special#upcase"])],0)
    assert oracle.supported?(symbol,[map.merge(line:symbol[:line])],0)
    refute oracle.supported?(symbol,[map.merge(line:symbol[:line],reached:[])],0)
    assert_empty oracle.derive(src.sub("_1","_2"),{"label"=>"::String"})
  end
end
