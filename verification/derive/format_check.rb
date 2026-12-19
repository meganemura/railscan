# frozen_string_literal: true
require_relative "bridge133"
require "open3"

# Audit the extraction again from definitions, before trusting the saved rows.
# Compares explicit returns and response registrations even for equal result types.
root,dir = ARGV
rows = Bridge133.inventory(root).to_h { [_1[:slots].last[:index],_1] }
plans = JSON.parse(File.read("#{dir}/exits.json")).fetch("plans")
paths = JSON.parse(File.read("#{dir}/paths.json"))
raise unless plans.size == 83 && plans.map { _1.fetch("slot") }.uniq.size == plans.size
raise unless paths.size == plans.size
log,ok = Open3.capture2e("lean","--run","#{__dir__}/FormatExit.lean","#{dir}/paths.json")
raise log unless ok.success?
bounds = JSON.parse(log.lines.last)
ledger = JSON.parse(File.read("#{dir}/actual.json"))
decls = RBS::Parser.parse_signature(File.read("#{dir}/candidate.rbs")).last
plans.each_with_index do |p,k|
  i = p.fetch("slot")
  row = rows.fetch(i)
  raise unless p["source"] == row[:body] && p["key"] == row[:key]
  nodes = [row[:node].body]
  # The order of child_nodes is lexical on the pinned Ruby subset.
  all = []
  until nodes.empty?
    n = nodes.pop
    all << n
    nodes.concat(n.compact_child_nodes.reverse)
  end
  calls = all.grep(Prism::CallNode).select { _1.receiver&.slice == "format" }
  observed = calls.map { [_1.name.to_s,_1.location.start_offset,_1.location.end_offset] }
  raise "all registrations #{i}" unless observed == p["registrations"]
  tail = row[:node].body.body.last
  calls = calls.select { _1.location.start_offset >= tail.location.start_offset }
  returns = all.grep(Prism::ReturnNode).map do |n|
    case n.arguments&.arguments&.first&.name
    when nil then raise if n.arguments; "implicit"
    when :render then "render"
    when :redirect_to,:redirect_back_or_to then "redirect"
    else raise n.slice
    end
  end
  raise "early #{i}" unless paths[k]["early"] == returns
  raise "registration #{i}" unless calls.map { _1.name.to_s } == p["formats"] &&
    paths[k]["handlers"].size == [1,calls.size].max
  calls.each_with_index do |call,j|
    next if call.block
    raise unless paths[k]["handlers"][j] == ["implicit"]
  end
  raise unless paths[k] == p.slice("early","handlers")
  owner,_,name = row[:key]
  ms = decls.select { _1.name.to_s == owner }.flat_map(&:members).select { _1.name.to_s == name }
  raise unless ms.one? && ms.first.overloads.one?
  mt = ms.first.overloads.first.method_type
  raise unless mt.type.param_to_s.empty? && !mt.block && ms.first.kind == :instance
  prior = File.readlines("#{root}/#{row[:path]}").take(row[:node].location.start_line-1)
  visibility = prior.map(&:strip).grep(/\A(private|public|protected)\z/).last
  raise "visibility #{i}" unless (ms.first.visibility || :public).to_s == (visibility || "public")
  ty = bounds.fetch(k).join(" | ")
  raise unless mt.type.return_type.to_s == ty && ledger[i].last == ty
end
puts "#{plans.size} exit plans checked"
