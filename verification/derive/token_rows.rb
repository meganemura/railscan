# frozen_string_literal: true
require_relative "bridge133"
require_relative "data_owner"
require_relative "owner_kinds"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "d8887dee9226e04d5d71f9746eda3254f50eb958e234d7ea9f50631b8353b572"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "e480328356f8db8eabd7b75978ecf51d0c922a626c1b4e1864e75c02a33f5988"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
bindings = DataOwner.bind(root,rows)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
schema = Bridge133.sha("#{root}/db/schema.rb")
raise unless schema == "4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
rule = "#{__dir__}/TokenRows.lean"
log,ok = Open3.capture2e("lean","--run",rule)
raise log unless ok.success?
raise unless a[644].last == "::Hash[::String, ::Float]" && a[781].last == "nil" &&
  a[395].last == "::Comment"
comments = File.read("#{root}/app/models/comment.rb")
raise unless comments.include?("Tokens = Data.define(:comment, :tokens)") &&
  defs[487][:key].last == "terms" && defs[488][:key].last == "count"
raise unless File.read("#{root}/app/models/hotspot_term_count.rb").include?("private_class_method :reconcile!")
laws = {
  "dispatch"=>"pinned closed calls, ordinary dispatch and persisted Comment IDs",
  "map"=>"Comment relation or array, standard Enumerable.map, normal ensure close",
  "data"=>"Ruby Data.define generates Comment::Tokens class; direct methods rebound by full site, no other constructions or later mutations of token array",
  "fts"=>"SQLite vocab instance rows Integer,String and String array JSON round trip; model abstracts order",
  "weights"=>"644 non-null term and weight, recalculate returns self",
  "bad"=>"Set from pluck(:id).to_set or Array from singleton sync; boolean bad, ordinary comparison and exists?",
  "batch"=>"AR delete_all row count, in_batches sum, normal completion",
  "notice"=>"781 unloaded relation block find_each nil",
  "upsert"=>"empty deltas return nil, nonempty upsert_all returns ActiveRecord::Result; String term tally or negated tally"
}
raise unless (cut-laws.keys).empty?
requires = {487=>%w[data map fts],488=>%w[data map fts],490=>%w[map data fts],632=>%w[batch],633=>%w[notice],
  638=>%w[map data fts weights bad],640=>%w[bad],642=>%w[weights],
  654=>%w[fts upsert],656=>%w[fts batch],658=>%w[fts upsert]}
plans = JSON.parse(log.lines.last).map do |i,types|
  r = defs.fetch(i)
  owner,side,name = r[:key]
  deps = ["dispatch"]+requires.fetch(i)
  raise unless r[:signature].all? { _1.first == "req" } && r[:slots].size == types.size
  if (deps & cut).empty?
    fragment << "class ::Comment::Tokens < ::Data\nend\n" if i == 490
    fragment << "class #{owner}\n  #{i==658 ? 'private ' : ''}def #{side=="singleton" ? "self." : ""}#{name}: (#{types[0...-1].join(", ")}) -> (#{types.last})\nend\n"
    r[:slots].zip(types).each do |s,t|
      raise if a[s[:index]].last
      a[s[:index]][1] = t
    end
  end
  {slot:i,key:r[:key],source:r[:body],types:types,deps:deps}
end
Dir.mkdir(out)
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
text,owners = OwnerKinds.check(root,text,repair:false)
OwnerKinds.check(root,text)
File.write("#{out}/owners.json",JSON.generate(owners))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/tokens.json",JSON.pretty_generate({plans:plans,bindings:bindings,laws:laws,schema:schema,digest:digest,cut:cut,rule:Bridge133.sha(rule),stats:stats,log:log}))
p stats
