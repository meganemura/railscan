# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
rows = ARGV.map do |path|
  before,boot,result = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  facts = result.fetch("sites")
  if boot.dig("data","pid")
    raise unless facts.all? { _1.dig("api","process") == boot.dig("data","pid") && _1.dig("api","raw") == boot.dig("data","raw") }
  end
  raise unless facts.all? { _1.fetch("boot") == boot.fetch("boot") && _1.fetch("status") == "conditional" }
  expected = {"direct"=>"::ActionController::scalar_parameter?","absent"=>"nil"}
  expected["copied"] = expected.fetch("direct") if ENV["COPIES"]
  expected["chosen"] = expected.fetch("direct") if ENV["BRANCH"]
  expected["transformed"] = "::Array[::ActionController::scalar_parameter?]" if ENV["YIELDED"]
  if ENV["MAPPED"]
    expected["many"] = "::Array[::ActionController::scalar_parameter?]"
    expected["missing"] = "::Array[nil]"
  end
  if ENV["ALIASES"]
    expected["saved_input"] = expected.fetch("direct")
    expected["saved_empty"] = "nil"
  end
  if ENV["CYCLE"]
    expected["left"] = expected.fetch("direct")
    expected["right"] = "nil"
    raise unless facts.select { %w[left right].include?(_1["method"]) }.all? { _1["leaves"].size == 2 }
  end
  if ENV["READERS"]
    expected["wrapped"] = expected["forwarded"] = expected.fetch("direct")
    raise unless facts.find { _1["method"] == "forwarded" }.fetch("chain").size == 3
  end
  if ENV["GUARDS"]
    expected["guarded"] = expected.fetch("direct")
    expected["exceptional"] = expected.fetch("direct")
  end
  expected["extract"] = expected.fetch("direct") if ENV["PRIVATE_INPUT"]
  raise unless facts.to_h { [_1["method"],_1["type"]] } == expected
  updated = before.fetch("client").dup
  if ENV["PRIVATE_INPUT"]
    type = "::ActionController::Parameters | ::Hash[::Symbol, ::Integer]"
    raise unless facts.find { _1["method"] == "extract" }.dig("formal","input") == type
    updated.sub!("private def extract: (untyped data)", "private def extract: ((#{type}) data)") or raise
  end
  expected.each do |name,type|
    prior = type.start_with?("::Array[") ? /(?:untyped|::Array\[untyped\])/ : /untyped/
    updated.sub!(/(def #{name}: .* -> )#{prior}$/) { $1+type } or raise
  end
  if ENV["OVERLOAD"]
    one = "(::ActionController::Parameters data) ?{ (?) -> untyped } -> ::ActionController::scalar_parameter?"
    two = "(::Hash[::Symbol, ::Integer] data) ?{ (?) -> untyped } -> nil"
    updated.sub!(/private def extract: .*$/, "private def extract: #{one}\n             | #{two}") or raise
  end
  if ENV["HELPERS"]
    raise unless result.fetch("helpers") == {"filtered"=>"::ActionController::Parameters"}
    updated.sub!(/(def filtered: .* -> )untyped$/) { $1+"::ActionController::Parameters" } or raise
  end
  if ENV["RETURN_EDGES"]
    edges = result.fetch("returns").to_h { [_1["method"],_1["type"]] }
    raise unless edges == {"selected"=>expected.fetch("direct"),"empty"=>"nil"}
    edges.each do |name,type|
      updated.sub!(/(def #{name}: .* -> )untyped$/) { $1+type } or raise
    end
  end
  if ENV["YIELD_TYPE"]
    generic = "[T] () ?{ (::ActionController::Parameters | ::Hash[::Symbol, ::Integer]) -> T } -> ::Array[T]"
    raise unless result.dig("generics","transform","method") == generic
    updated.sub!(/def transform: .*$/, "def transform: #{generic}") or raise
  end
  if ENV["OVERLOAD"] && ENV["HELPERS"] && ENV["RETURN_EDGES"]
    bodies = result.dig("after","results").to_h { [_1.fetch("name"),_1["body"]] }
    raise unless bodies.fetch("empty") == "nil" && bodies.fetch("selected") == "(::ActionController::scalar_parameter | nil)"
  end
  if ENV["PERMIT_API"]
    api = result.fetch("api_snapshot")
    raise unless api.fetch("failed").empty? && api.fetch("diagnostics").empty?
    snapshots = [before.fetch("before"),api,result.fetch("after")]
    raise unless snapshots.map { |s| s.fetch("results").find { _1["name"] == "filtered" }.fetch("body") } ==
      %w[untyped ::ActionController::Parameters ::ActionController::Parameters]
  end
  raise unless result.fetch("text") == updated
  calls = [before.fetch("before"),result.fetch("after")].map do |snapshot|
    raise unless snapshot.fetch("failed").empty? && snapshot.fetch("diagnostics").empty?
    snapshot.fetch("calls").map { _1.values_at("path","line","name","kind") }.sort
  end
  raise unless calls.uniq.one?
  if %w[BRANCH GUARDS COPIES READERS CYCLE].all? { ENV[_1] }
    totals = [before.fetch("client"),updated].map do |ctrl|
      declarations = (before.fetch("raw")+ctrl).lines.grep(/^  def \w+:/)
      counts = declarations.map do |line|
        slots = []
        slots << false if line.include?("(untyped ")
        slots << !line.split(" -> ").last.include?("untyped") unless line.include?("def initialize:")
        slots
      end
      [counts.flatten.count(true),counts.flatten.size + 1,counts.count(&:all?),counts.count(&:none?)]
    end
    expected_totals = ENV["ALIASES"] ? [[2,41,2,28],[14,41,11,16]] : [[2,35,2,23],[12,35,9,13]]
    if ENV["MAPPED"] && ENV["YIELDED"] && ENV["YIELD_TYPE"] && ENV["ALIASES"]
      expected_totals = [[2,49,2,34],[18,49,15,18]]
    end
    raise totals.inspect unless totals == expected_totals
  end
  p [calls.first.count { _1.last == "typed" },calls.first.size]
  [calls,updated,before.fetch("raw")]
end
raise unless rows.uniq.one?
