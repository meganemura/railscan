# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,source,target,*files = ARGV
reports = files.map { JSON.parse(File.read(_1)).last }
raise unless reports.size == 2 && reports.all? { _1.fetch("entries").empty? && _1.fetch("lost").empty? }
classes = JSON.parse(File.read("#{source}/data.json")).fetch("ledger").to_h { [_1["name"],_1["fields"]] }
FileUtils.cp_r(source,target)
rows = Inventory.measure(app,"#{source}/sig")
def resolve(reports,path,node)
  l = node.location
  key = [path,{"line"=>l.start_line,"column"=>l.start_character_column},
         {"line"=>l.end_line,"column"=>l.end_character_column},node.name.to_s]
  reports.map do |r|
    hits = r["calls"].zip(r["expressions"]).select { |c,_| c.first == key }
    return unless hits.one? && hits.first.first[1] == "typed"
    hits.first
  end
end
ledger = rows.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped")
  body = r[:node].body
  next unless Prism::StatementsNode === body && body.body.one?
  leaf = body.body.first
  cursor = leaf
  path = []
  while Prism::CallNode === cursor && !cursor.block && !cursor.safe_navigation?
    edges = resolve(reports,r[:path],cursor)
    break unless edges
    path << edges
    break if [:new,:[]].include?(cursor.name)
    cursor = cursor.receiver
  end
  next unless Prism::CallNode === cursor && [:new,:[]].include?(cursor.name) && Prism::ConstantReadNode === cursor.receiver
  model = "::#{cursor.receiver.slice}"
  fields = classes[model]
  next unless fields && path.size >= 2 && path.last.all? { _1.first.last == ["#{model}.#{cursor.name}"] }
  values = path.first.map { _1.last[1] }.uniq
  next unless values.one?
  decl = r[:decl].delete_suffix("untyped")
  if path.first.all? { _1.last.first == "specified" } && Inventory.concrete?(values.first)
    decl += values.first
  elsif path.size == 2 && fields.include?(leaf.name.to_s) && r[:params].one? && r[:node].parameters.requireds.one?
    args = cursor.arguments.arguments
    next unless args.size == fields.size && args.none? { Prism::SplatNode === _1 || Prism::KeywordHashNode === _1 }
    selected = args.fetch(fields.index(leaf.name.to_s))
    arg = r[:params].first
    next unless Prism::LocalVariableReadNode === selected && selected.name.to_s == arg
    next unless decl.sub!(": (untyped #{arg})",": [Input] (Input #{arg})")
    decl += "Input"
  else
    next
  end
  file = "#{target}/sig/#{r[:file]}"
  text = File.read(file)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],decl)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  r.slice(:key,:site,:path,:sha,:decl,:body).merge(edges:path,new_decl:decl)
end
p ledger.map { _1[:new_decl] }
p [Inventory.summary(rows),Inventory.summary(Inventory.measure(app,"#{target}/sig"))]
File.write("#{target}/readers.json",JSON.pretty_generate({ledger:,verified:false,
  requires:"Data registration stable, positional identity only for unchanged field, all receiver calls stable"}))
