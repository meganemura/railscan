# frozen_string_literal: true
require_relative "inventory"
require_relative "pair"
require_relative "supers"
require "fileutils"

root, out, dest = ARGV
src = "#{root}/sig/sigfactory"
rows = Inventory.measure(root,src)
plans = JSON.parse(File.read("#{out}/plan.json"))
pairs = JSON.parse(File.readlines("#{dest}/results.json").last)
raise "changed plans" unless pairs.map(&:first) == plans.map { _1.fetch("id") }.uniq
edits = Hash.new { |h,k| h[k]=[] }
changes = []
specializations = {}
plans.zip(pairs).each do |plan,(id,type)|
  next unless type
  r = rows.find { [_1[:path],_1[:site][1],plan["slot"]].join("@") == id }
  raise id unless r && plan["deps"].include?("source/#{r[:sha]}") && plan["body"] == r[:body]
  f = r.fetch(:member).overloads.first.method_type.type
  ps = [*f.required_positionals,*f.optional_positionals,f.rest_positionals,
        *f.trailing_positionals,*f.required_keywords.values,*f.optional_keywords.values,f.rest_keywords].compact
  slot = plan.fetch("slot")
  if plan["rule"] == "optionalAdjust"
    mt = r.fetch(:member).overloads.first.method_type
    loc = mt.location
    raise id unless r[:block] && slot == r[:slots]-2 && mt.type_params.empty? &&
      loc.source.end_with?(" ?{ (?) -> untyped } -> untyped")
    start = loc.end_pos - "(?) -> untyped } -> untyped".size
    edits[r[:file]] << [loc.start_pos,loc.start_pos,"[A] ",""]
    edits[r[:file]] << [start,start+"(?) -> untyped".size,type,"(?) -> untyped"]
    changes << [id,r[:key],slot,type]
    next
  end
  loc = (slot == r[:slots]-1 ? f.return_type : ps.fetch(slot).type).location
  original = plan["deps"].include?("body-only/direct initialize result") ? "void" : "untyped"
  raise id unless loc.source == original && Inventory.concrete?(type)
  edits[r[:file]] << [loc.start_pos,loc.end_pos,type,original]
  if plan["rule"] == "pair"
    specializations[r[:file]] = [r[:key].first,plan["deps"].grep(%r{^members/}).fetch(0).split("/").drop(1)]
  end
  changes << [id,r[:key],slot,type]
end
target = "#{dest}/sig"
raise "use a fresh directory" if File.exist?(target)
FileUtils.cp_r(src,target)
edits.each do |path, list|
  file = "#{target}/#{path}"
  s = File.read(file)
  list.sort.reverse_each do |i,j,type,original|
    raise path unless s[i...j] == (original || "untyped")
    s[i...j] = type
  end
  Pair.specialize(s,*specializations[path]) if specializations.key?(path)
  RBS::Parser.parse_signature(s)
  File.write(file,"# Conditional research only. Not approved for refactoring.\n" + s)
end
if plans.zip(pairs).any? { |p,(_,t)| t && p["rule"] == "streamExecutor" }
  # Research dependency only, this class is absent from shop's generated RBS.
  file = "#{target}/research_executor.rbs"
  File.open(file,"wx") { _1.write("# Conditional API premise only\nmodule ::Concurrent\n  class ThreadPoolExecutor\n  end\nend\n") }
end
plans.zip(pairs).each do |p,(_,t)|
  Supers.apply(target,p) if t && p["rule"] == "nilSuper" && ENV["RAW_SUPER"] != "1"
end
after = Inventory.measure(root,target)
raise unless after.map { _1[:key] } == rows.map { _1[:key] }
a,b = [rows,after].map { Inventory.summary(_1) }
raise unless b[:typed]-a[:typed] == changes.length
summary = {before:a,after:b,delta:changes.size,confirmed:0}
puts JSON.generate(summary)
File.write("#{dest}/summary.json",JSON.pretty_generate(summary))
File.write("#{dest}/after.json",JSON.pretty_generate(after.map { _1.except(:node,:member) }))
File.write("#{dest}/changes.json",JSON.pretty_generate(changes))
