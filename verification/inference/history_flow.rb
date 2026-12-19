# frozen_string_literal: true
require "sigfactory"
require "fileutils"
require File.expand_path("verification/derive/inventory")

root,source = ARGV
data = JSON.parse(File.read("#{root}/inputs.json"))
origin = "#{root}/origin"
FileUtils.cp_r(source,origin)
FileUtils.cp("#{root}/appcopy/sig/sigfactory/history_probes.rbs","#{origin}/sig")
index = Inventory.index("#{origin}/sig")
%w[generated primary].each do |stage|
  target = "#{root}/#{stage}"
  FileUtils.cp_r(origin,target)
  ledger = data.fetch("rows").map do |r|
    fact = r.fetch("fact")
    col = fact.fetch("column")
    model = fact.fetch("model")
    primary = r["owner"] == "ActiveRecord::AttributeMethods::PrimaryKey" && r["primary"] == col &&
      %w[id_was id_in_database].include?(r["name"])
    next r.merge(reason:"owner") unless r["provider"] == model || (stage == "primary" && primary)
    entries = index[["::#{model}",:instance,r["name"].to_sym]]
    next r.merge(reason:"missing or ambiguous") unless entries.one?
    file,member = entries.first
    old = member.location.source
    next r.merge(reason:"existing declaration") unless old == "def #{r['name']}: () -> untyped"
    pattern,template = Sigfactory::Signatures::ATTRIBUTE_METHODS.find { |pat,_| format(pat,col) == r["name"] }
    raise unless template == (r["pair"] ? "() -> %{change}" : "() -> %{was}")
    value = Sigfactory::Signatures.optional("::#{fact.fetch('reads')}")
    new_decl = "def #{r['name']}: " + format(template,was:value,change:"[#{value}, #{value}]?")
    path = "#{target}/sig/#{file}"
    text = File.read(path)
    raise unless text.scan(old).one? && text.sub!(old,new_decl)
    RBS::Parser.parse_signature(text)
    File.write(path,text)
    r.merge(file:,old:,new_decl:,pattern:,template:)
  end
  p [stage,ledger.map { _1[:reason] || :derived }.tally]
  File.write("#{target}/history.json",JSON.pretty_generate({verified:false,ledger:,rails:data["rails"],
    assumes:"standard ActiveRecord history, cast and deserialization including external inputs fit the registered type or nil, no raw writes bypassing conversion; stable owner, one primary column for primary stage",
    revoke:"regenerate from origin if source, schema, owner, registration or template changes"}))
end
