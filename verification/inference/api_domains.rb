# frozen_string_literal: true

require "fileutils"
require File.expand_path("verification/derive/inventory")

root,source,out = ARGV
raise if File.exist?(out)
rows = Inventory.measure(root,source)
index = Inventory.index(source)
namespaces = JSON.parse(File.read("#{root}/.sigfactory/facts.json")).fetch("namespaces")
proof = []
edits = Hash.new { |h,k| h[k] = [] }
extra = []
namespaces.each do |ns|
  next unless ns.dig("record","kind") == "data"
  owner = "::#{ns['name']}"
  init = rows.find { _1[:key] == [owner,:instance,:initialize] && _1[:body] == "super" }
  next unless init
  ns["record"]["fields"].each do |field|
    i = init[:params].index { _1.start_with?("#{field}:") }
    next unless i && Inventory.concrete?(init[:types][i])
    entries = index[[owner,:instance,field.to_sym]]
    next unless entries&.one? && entries.first.last.overloads.one?
    file,m = entries.first
    loc = m.overloads.first.method_type.type.return_type.location
    next unless loc.source == "untyped"
    edits[file] << [loc.start_pos,loc.end_pos,init[:types][i]]
    proof << {rule:"Data keyword projection",owner:,field:,type:init[:types][i],sha:init[:sha],
              requires:"ordinary forwarding and generated reader, all construction paths respect domain"}
  end
end
naming = index[["::ActiveRecord::Base",:instance,:model_name]]
if naming&.one? && naming.first.last.overloads.one?
  file,m = naming.first
  loc = m.overloads.first.method_type.type.return_type.location
  if loc.source == "untyped" && !index.keys.any? { _1.first == "::ActiveModel::Name" }
    edits[file] << [loc.start_pos,loc.end_pos,"::ActiveModel::Name"]
    extra << "class ::ActiveModel::Name\n  def human: () -> ::String\n           | (untyped options) -> untyped\nend\n"
    proof << {rule:"ActiveModel Naming",requires:"stock model_name and ordinary String translations for default human"}
  end
end
string_type = "::ActiveModel::Type::String"
unless index.key?([string_type,:instance,:cast])
  extra << "class #{string_type}\n  def cast: (untyped value) -> ::String?\nend\n"
  proof << {rule:"Rails string cast",requires:"ordinary String conversion and nil branch; no custom return from conversions"}
end
FileUtils.mkdir_p(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
unless extra.empty?
  RBS::Parser.parse_signature(extra.join)
  File.open("#{dest}/conditional_contracts.rbs","wx") { _1.write(extra.join) }
end
edits.each do |file,list|
  text = File.read("#{dest}/#{file}")
  list.sort.reverse_each do |a,b,type|
    raise unless text[a...b] == "untyped"
    text[a...b] = type
  end
  RBS::Parser.parse_signature(text)
  File.write("#{dest}/#{file}",text)
end
File.write("#{out}/api.json",JSON.pretty_generate({verified:false,proof:,
  revoke:"recompute on any change to upstream domains, Rails API, overrides or boot"}))
