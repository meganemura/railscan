# frozen_string_literal: true
require "fileutils"
require_relative "column_uses"
require File.expand_path("verification/derive/inventory")
app,base,attrs,out = ARGV
raise if File.exist?(out)
FileUtils.cp_r(base,out)
source = "#{base}/sig"
rows = Inventory.measure(app,source)
idx = Inventory.index(source)
models = JSON.parse(File.read("#{app}/.sigfactory/facts.json")).fetch("models").to_h { [_1.fetch("name"),_1] }
facts = JSON.parse(File.read(attrs))
uses = ColumnUses.inventory(app,ARGV.drop(4))
items = rows.filter_map do |r|
  body = r[:node].body
  next unless Prism::StatementsNode === body && body.body.one?
  query = body.body.first
  next unless Prism::CallNode === query && [:pluck,:pick].include?(query.name) && !query.block
  all = query.receiver
  next unless Prism::CallNode === all && all.name == :all && !all.arguments && !all.block && Prism::ConstantReadNode === all.receiver
  model = all.receiver.slice
  next unless models.key?(model) && query.arguments&.arguments&.size.to_i >= 2
  cols = query.arguments.arguments.map { Prism::SymbolNode === _1 ? _1.unescaped : nil }
  types = cols.map do |col|
    next unless col
    schema = models[model]["attributes"].find { _1["name"] == col }
    next unless schema
    adapter = facts.find { _1["model"] == model && _1["column"] == col }
    if adapter
      raise unless Digest::SHA256.file("#{app}/#{adapter["path"]}").hexdigest == adapter["sha"] && adapter["adapter"] == schema["type"]
    end
    domain = adapter ? "::#{adapter.fetch("reads")}" : schema["reads"]
    next unless domain && Inventory.concrete?(domain)
    {schema:,adapter:,type:schema["null"] ? "(#{domain})?" : domain}
  end
  r.slice(:file,:path,:sha,:body,:key,:decl).merge(model:,selector:query.name,cols:,types:)
end
mod = "::ActiveRecord::Scoping::Named::ClassMethods"
def rewrite(out,path,old,new_text)
  file = "#{out}/sig/#{path}"
  text = File.read(file)
  raise old unless text.sub!(old,new_text)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
end
path,member = idx[[mod,:instance,:all]].fetch(0)
rewrite(out,path,"module #{mod}","module #{mod}[out Relation]")
decl = member.location.source
raise unless decl.end_with?("-> untyped")
rewrite(out,path,decl,decl.delete_suffix("untyped")+"Relation")
rewrite(out,"active_record/base.rbs","extend #{mod}","extend #{mod}[untyped]")
items.group_by { _1[:model] }.each do |model,queries|
  relation = "::#{model}::ActiveRecord_Relation"
  queries.group_by { _1[:selector] }.each do |selector,group|
    entries = idx[[relation,:instance,selector]]
    raise unless entries.one?
    file,m = entries.first
    if selector == queries.first[:selector]
      text = File.read("#{out}/sig/#{file}")
      header = text.lines.find { _1.start_with?("class ::#{model} <") }
      rewrite(out,file,header,header+"  extend #{mod}[#{relation}]\n")
    end
    clauses = group.filter_map do |q|
      next if q[:types].any?(&:nil?)
      collision = group.any? do |other|
        other[:cols].include?(nil) && other[:cols].length == q[:cols].length &&
          other[:cols].zip(q[:cols]).all? { |a,b| !a || a == b }
      end
      q[:conflicts] = uses.select { ColumnUses.overlap?(_1,selector,q[:cols]) }
      q[:excluded] = q[:conflicts].select { _1[:receiver] && _1[:receiver] != relation }
      collision ||= (q[:conflicts] - q[:excluded]).any? unless ENV["DIRECT_ONLY"] == "1"
      q[:collision] = collision
      next if collision && ENV["NAIVE"] != "1"
      tuple = "[#{q[:types].map { _1[:type] }.join(', ')}]"
      type = selector == :pluck ? "::Array[#{tuple}]" : "#{tuple}?"
      q[:answer] = type
      rewrite(out,q[:file],q[:decl],q[:decl].delete_suffix("untyped")+type) if q[:decl].end_with?("-> untyped")
      "(#{q[:cols].map { ":#{_1}" }.join(', ')}) -> #{type}"
    end.uniq
    next if clauses.empty?
    old = m.location.source
    rewrite(out,file,old,old.sub("def #{selector}: ","def #{selector}: "+clauses.join("\n           | ")+"\n           | "))
  end
end
p items.map { [_1[:key].last,_1[:answer],_1[:collision]] }
File.write("#{out}/columns.json",JSON.pretty_generate({items:,verified:false,requires:"ordinary Model.all and fresh unmodified SQL results, no joins or projection aliases, standard adapter reads and database nullability, no external dynamic columns overlapping the proposed signatures"}))
