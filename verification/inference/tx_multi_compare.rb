# frozen_string_literal: true
require "json"
require "prism"

# Four logs in control/scarp, treatment/scarp, control/steep,
# treatment/steep order. Require an identical input and all existing edges.
raise unless ARGV.size == 4
runs = ARGV.map { |path| File.readlines(path).grep(/^\{/).map { JSON.parse(_1) } }
raise unless runs.map { |a,_,_| a.values_at("boot","raw","source") }.uniq.one?
cls = Prism.parse(runs.first.first.fetch("source")).value.statements.body.last
defs = cls.body.body.grep(Prism::DefNode)
fields = defs.flat_map { _1.body.body.grep(Prism::InstanceVariableWriteNode) }.map(&:name).uniq
args = defs.flat_map { _1.parameters&.requireds.to_a }
raise unless [defs.size,args.size,fields.size] == (ENV["TX_ALT_USE"] ? [54,31,6] : ENV["TX_RECOVER"] ? [51,31,6] : [42,25,5])

def snapshot(row)
  raise unless row["failed"].empty?
  calls = row["calls"].map { _1.values_at("line","name","kind","reached") }.sort
  bodies = row["results"].map { _1.values_at("line","name","body") }.sort
  [calls,bodies]
end

pairs = runs.each_slice(2).map do |before,after|
  raise unless before.take(2) == after.take(2)
  a,b,c = before
  d = after.last
  snaps = [a["before"],b["mid"],c["after"],d["after"]]
  raise unless snaps.map { _1.fetch("diagnostics") }.uniq.one?
  (initial,_),(mid,_),(old,prev),(current,now) = snaps.map { snapshot(_1) }
  raise unless initial == mid
  if ENV["TX_ALT_USE"]
    raise unless mid-old == [[185,"size","untyped",[]],[220,"length","untyped",[]]]
    raise unless old-mid == [[185,"size","typed",["::String#size"]],[220,"length","typed",["::String#length"]]]
  elsif ENV["TX_RECOVER"]
    raise unless mid-old == [[185,"size","untyped",[]]] && old-mid == [[185,"size","typed",["::String#size"]]]
  else
    raise unless mid == old
  end
  raise unless c["proof"] == d["proof"].slice(*c["proof"].keys)
  [c,d].each do |log|
    log.fetch("proof").each_value do |fact|
      next unless fact["parameter"]
      raise unless fact.dig("heap","status") == "required"
    end
  end
  if ENV["TX_ALT_USE"]
    raise unless d["proof"].keys - c["proof"].keys == %w[read_lost read_conditional]
    raise unless d["proof"].values.all? { _1["boot"] == a["boot"] }
    raise unless old == current
    raise unless d.dig("proof","read_lost","normal") == ["false"]
    raise unless d.dig("proof","read_conditional","normal") == ["Result","false"]
    raise if d["candidate"].include?("@buffer:")
    raise unless prev-now == [[221,"overwritten","untyped"],[222,"maybe_written","untyped"],[223,"missing_write","untyped"]]
    raise unless now-prev == [[221,"overwritten","false"],[222,"maybe_written","(::String | false)"],[223,"missing_write","(nil | false)"]]
  elsif ENV["TX_RECOVER"]
    raise unless d["proof"].keys - c["proof"].keys == ["recover"]
    raise unless d["proof"].values.all? { _1["boot"] == a["boot"] }
    raise unless old-current == [[220,"length","untyped",[]]] && current-old == [[220,"length","typed",["::String#length"]]]
    raise unless prev-now == [[219,"use_recovered","untyped"],[220,"size_recovered","untyped"]]
    raise unless now-prev == [[219,"use_recovered","::Integer"],[220,"size_recovered","::Integer"]]
    raise unless d["candidate"].include?("def recover: [Result] (Result raw)")
    raise if d["candidate"].include?("@buffer:")
  else
    raise unless (d["proof"].keys - c["proof"].keys).sort == %w[explain explain_text]
    raise unless d["proof"].values.all? { _1["boot"] == a["boot"] }
    raise unless old-current == [[185,"size","untyped",[]]] && current-old == [[185,"size","typed",["::String#size"]]]
    raise unless prev-now == [[185,"reason_length","untyped"],[186,"reason_number","untyped"]]
    raise unless now-prev == [[185,"reason_length","::Integer"],[186,"reason_number","::Integer"]]
  end
  raise unless d["candidate"].include?("def explain: [Result] (Result raw)") &&
    d["candidate"].include?("def explain_text: () ?{ (?) -> untyped } -> (::String)")
  [c,d].each do |log|
    rbs = log["candidate"]
    raise if rbs.match?(/^  @(pending|issue_reason):/)
    complete = Hash.new(0)
    returns = inputs = 0
    defs.each do |fn|
      rows = log["after"]["results"].select { _1["name"] == fn.name.to_s }
      raise unless rows.one?
      typed = rows.first["body"] == "untyped" ? 0 : 1
      returns += typed
      signature = rbs.lines.find { _1.start_with?("  def #{fn.name}:") } or raise
      solved = fn.parameters&.requireds.to_a.count do |p|
        next true if signature.include?("[Result] (Result #{p.name})")
        raise signature unless signature.include?("untyped #{p.name}")
        false
      end
      inputs += solved
      n = typed + solved
      complete[n.zero? ? :open : n == 1 + fn.parameters&.requireds.to_a.size ? :full : :partial] += 1
    end
    storage = fields.count { |field| rbs.lines.any? { _1.start_with?("  #{field}:") && !_1.include?("untyped") } }
    puts JSON.generate(returns:,inputs:,storage:,complete:,typed:returns+inputs+storage,total:defs.size+args.size+fields.size)
  end
  puts JSON.generate(lost:old-current,gained:current-old,removed:prev-now,added:now-prev,
    typed:current.count { _1[2]=="typed" },total:current.size,diagnostics:snaps.last["diagnostics"].size)
  [old,current,prev,now,c["candidate"],d["candidate"]]
end
raise unless pairs.uniq.one?
