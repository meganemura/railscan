# frozen_string_literal: true
require_relative "bridge133"
require "open3"

# Only decompose union, intersection, optional and boolean. No class subtyping,
# overload interpretation or assumption that equal names imply equal evidence.
def atoms(t)
  case t
  when RBS::Types::Union then t.types.flat_map { atoms(_1) }.uniq.sort
  when RBS::Types::Optional then (atoms(t.type)+[["nil"]]).uniq.sort
  when RBS::Types::Intersection
    t.types.reduce([[]]) { |acc,x| acc.product(atoms(x)).map { |a,b| (a+b).uniq.sort }.uniq.sort }
  when RBS::Types::Bases::Bool then [["false"],["true"]]
  else [[t.to_s]]
  end
end

root,dir,peer,out = ARGV
raw = JSON.parse(File.read(peer))
raise unless Digest::SHA256.hexdigest(JSON.generate(raw)+"\n") == "7a51417a847e829962cb8c2ef4606bf771672fb6de025542d2b590a1e7237d55"
four = raw.to_h { [_1.take(3),_1.drop(3)] }
raise unless raw.size == 262 && four.size == 262 && raw.count(&:last) == 75
ledger = JSON.parse(File.read("#{dir}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == ledger.map(&:first)
evidence = rows.filter_map do |r|
  next unless r[:path].start_with?("app/controllers/")
  key = [r[:path],r[:node].name_loc.start_offset,r[:key].last]
  other,changed = four.delete(key) || raise(key.inspect)
  i = r[:slots].last[:index]
  mine = ledger.fetch(i).last
  l = mine ? atoms(RBS::Parser.parse_type(mine)) : []
  rr = other == "untyped" || key.last == "period" ? [] : atoms(RBS::Parser.parse_type(other))
  status = if key.last == "period" then "structural"
    elsif l.empty? && rr.empty? then "neither"
    elsif l.empty? then "four"
    elsif rr.empty? then "three"
    elsif mine == other then "literal"
    elsif l == rr then "same_atoms"
    elsif (l-rr).empty? then "left_subset"
    elsif (rr-l).empty? then "right_subset"
    else "different"
    end
  {index:i,key:key,owner:r[:key].first,sha:r[:sha],mine:mine,other:other,left:l,right:rr,
    changed:changed,status:status}
end
raise unless four.empty? && evidence.size == 262
Dir.mkdir(out)
File.write("#{out}/overlap.json",JSON.pretty_generate(evidence))
rule = "#{__dir__}/CompareTypes.lean"
log,ok = Open3.capture2("lean","--run",rule,"#{out}/overlap.json")
raise log unless ok.success?
labels = JSON.parse(log.lines.last)
raise unless labels.size == evidence.size
evidence.zip(labels).each { |r,l| r[:implication]=l }
stats = [evidence,evidence.select { _1[:changed] }].map do |set|
  {syntax:set.map { _1[:status] }.tally,logic:set.map { _1[:implication] }.tally}
end
File.write("#{out}/summary.json",JSON.pretty_generate({stats:stats,audit:log,rule:Bridge133.sha(rule),
  inputs:[peer,"#{dir}/actual.json"].map { Bridge133.sha(_1) },rows:evidence,added:[],verified:[]}))
p stats
