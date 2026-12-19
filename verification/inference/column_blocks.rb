# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,source,target = ARGV
raise if File.exist?(target)
reports = %w[scarp steep].map { JSON.parse(File.read("#{source}/#{_1}.json")).first }
raise unless reports.all? { _1["entries"].empty? }
items = if File.file?("#{source}/contexts-proof.json")
          JSON.parse(File.read("#{source}/contexts-proof.json")).fetch("ledger").filter_map do |entry|
            next unless entry["columns"] && entry["result"]
            entry.merge("selector"=>"pluck","answer"=>entry["result"],"cols"=>entry["columns"].map { _1["field"]["name"] },"types"=>entry["columns"])
          end
        else
          JSON.parse(File.read("#{source}/columns.json")).fetch("items")
        end
rows = Inventory.measure(app,"#{source}/sig")
FileUtils.cp_r(source,target)
proof = rows.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped")
  body = r[:node].body
  next unless Prism::StatementsNode === body && body.body.one?
  map = body.body.first
  next unless Prism::CallNode === map && map.name == :map && !map.safe_navigation? && !map.arguments
  recv = map.receiver
  next unless Prism::CallNode === recv && !recv.receiver && !recv.arguments && !recv.block
  origin = items.select { _1["key"] == [r[:key].first,"instance",recv.name.to_s] && _1["answer"] && _1["selector"] == "pluck" }
  next unless origin.one?
  block = map.block
  next unless Prism::BlockNode === block && Prism::StatementsNode === block.body && block.body.body.one?
  params = block.parameters&.parameters&.requireds
  next unless params && params.length == origin.first["cols"].length && params.all? { Prism::RequiredParameterNode === _1 }
  leaf = block.body.body.first
  next unless Prism::CallNode === leaf && !leaf.block && !leaf.arguments && Prism::LocalVariableReadNode === leaf.receiver
  i = params.index { _1.name == leaf.receiver.name }
  next unless i
  evidence = reports.map do |report|
    pairs = report["calls"].zip(report["expressions"])
    [recv,map,leaf].map do |node|
      l = node.location
      finish = if node.block && report["reader"] == "Sigfactory::ScarpProject" then node.message_loc else l end
      key = [r[:path],{"line"=>l.start_line,"column"=>l.start_character_column},
             {"line"=>finish.end_line,"column"=>finish.end_character_column},node.name.to_s]
      hits = pairs.select { _1.first.first == key }
      raise unless hits.one? && hits.first.first[1] == "typed"
      hits.first
    end
  end
  next unless evidence.all? do |receiver,head,terminal|
    receiver.first.last == ["#{r[:key].first}##{recv.name}"] && head.first.last == ["::Array#map"] &&
      terminal.last[2] == origin.first["types"][i]["type"] && terminal.last.first == "specified"
  end
  values = evidence.map { _1.last.last[1] }.uniq
  next unless values.one? && values.first.match?(/\A::[A-Z][\w:]*\z/)
  result = "::Array[#{values.first}]"
  file = "#{target}/sig/#{r[:file]}"
  text = File.read(file)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],r[:decl].delete_suffix("untyped")+result)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  r.slice(:key,:body,:sha,:path,:site,:decl).merge(result:,evidence:,column:i,origin:origin.first)
end
File.write("#{target}/blocks.json",JSON.pretty_generate({proof:,verified:false,
  assumes:"standard map, ordered independent tuple fields, no intervening mutation or alternate dynamic targets"}))
p proof.map { _1.values_at(:key,:column,:result) }
p Inventory.summary(Inventory.measure(app,"#{target}/sig"))
