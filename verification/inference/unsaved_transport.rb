# frozen_string_literal: true
require_relative "aligned_exit"

# Refine only already witnessed non-array AR.new paths and their closed
# dispatch joins. Keep a disjunction of intersections, never distribute
# each state interface over unrelated receiver alternatives.
module UnsavedTransport
  module_function
  def derive(entry,contracts)
    fields = entry.dig("origin","fields")
    return unless fields.is_a?(Hash) && fields["helper"] && fields["via"] && fields["chain"]&.last == "ApplicationRecord"
    owner = fields["chain"].first
    type = "::"+owner
    return unless entry["after"].end_with?(" -> "+type)
    key = [owner,"singleton","new"]
    target = contracts[key]
    result = type+" & "+type+"::_Unsaved"
    return unless target && target[:types].uniq == [result]
    {type:result,edges:[{dispatch:key,contract:target}]}
  end

  def join(entry,fresh)
    fields = entry.dig("origin","fields")
    return unless fields.is_a?(Hash) && fields["write"] && fields["raise_line"]
    deps = fields["dependencies"]
    return unless deps&.any? && deps.all? { |d| fresh[d["key"]] && fresh[d["key"]][:type].split(" & ").first == d["result"] }
    return unless entry["after"].end_with?(" -> ("+deps.map { _1["result"] }.uniq.join(" | ")+")")
    types = deps.map { "("+fresh[_1["key"]][:type]+")" }.uniq
    {type:"("+types.join(" | ")+")",edges:deps.map { |d| {dispatch:d["key"],type:fresh[d["key"]][:type]} }}
  end
end

if $PROGRAM_NAME == __FILE__
  root,ledger,out = ARGV
  contracts = AlignedExit.contracts(root)
  data = JSON.parse(File.read(ledger))
  entries = data.fetch("evidence")
  fresh = {}
  entries.each do |e|
    row = UnsavedTransport.derive(e,contracts)
    fresh[e["key"]] = row if row
  end
  files = {}
  entries.each do |e|
    owner,_,name = e["key"]
    row = fresh[e["key"]] || UnsavedTransport.join(e,fresh)
    next unless row
    origin = e["origin"]
    raise unless origin["sha"] == data["sources"].fetch(origin["path"]) && e["boot"]==data["boot"]
    rel = origin["path"].delete_prefix("app/controllers/").sub(/\.rb$/,".rbs")
    sig = files[rel] || File.read(File.join(root,rel))
    raise unless sig.include?("class ::#{owner} <")
    old = "def #{name}: "+e["after"]
    raise unless sig.lines.count { _1.chomp.end_with?(" "+old) } == 1
    origin["state"] = row.merge(previous:e["after"],assumes:"standard constructor contract and immediate return without state-changing callback or intervening write; revoke if any dispatch arm or overload changes")
    e["after"] = e["after"].rpartition(" -> ").first+" -> ("+row[:type]+")"
    files[rel] = sig.sub(old,"def #{name}: "+e["after"])
    p [name,row[:type]]
  end
  raise if files.empty? || File.exist?(out)
  files.each do |rel,sig|
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
