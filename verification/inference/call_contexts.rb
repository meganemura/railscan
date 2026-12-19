# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,source,registration,attrs,out = ARGV
raise if File.exist?(out)
FileUtils.cp_r(source,out)
rows = Inventory.measure(app,"#{source}/sig")
dispatch = rows.group_by { |r| "#{r[:key].first}##{r[:key].last}" if r[:key][1] == :instance }
records = JSON.parse(File.read(registration)).fetch("ledger")
models = JSON.parse(File.read("#{app}/.sigfactory/facts.json")).fetch("models").to_h { [_1["name"],_1] }
adapters = JSON.parse(File.read(attrs))
reports = %w[scarp steep].map { JSON.parse(File.read("#{source}/#{_1}.json")).first }
raise unless reports.all? { _1["entries"].empty? }
require_relative "context_terms"
ledger = rows.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped")
  call = single(r)
  next unless call && !call.block && !call.safe_navigation? && call.arguments
  loc = call.location
  key = [r[:path],{"line"=>loc.start_line,"column"=>loc.start_character_column},
         {"line"=>loc.end_line,"column"=>loc.end_character_column},call.name.to_s]
  origins = reports.map do |rep|
    next unless rep.dig("sources",r[:path]) == r[:sha]
    hits = rep["calls"].select { _1.first == key }
    hits.first.last if hits.one? && hits.first[1] == "typed"
  end.uniq
  next unless origins.size == 1 && origins.first&.size == 1 && origins.first.first
  matches = dispatch[origins.first.first]
  next unless matches&.one?
  callee = matches.first
  next unless reports.all? { _1.dig("sources",callee[:path]) == callee[:sha] }
  expr = single(callee)
  next unless expr && !expr.block && !expr.safe_navigation?
  params = callee[:params]
  args = call.arguments.arguments
  next unless args.size == params.size && callee[:node].parameters&.requireds&.size == params.size
  next if args.any? { Prism::SplatNode === _1 || Prism::KeywordHashNode === _1 }
  meta = r.slice(:key,:path,:sha,:site,:body,:decl).merge(callee:callee.slice(:key,:path,:sha,:site,:body),origins:)
  type = if expr.name == :pluck
           projection(expr,params,args,models,adapters,meta,app)
         else
           update_result(expr,params,args,records,meta,app)
         end
  next meta.merge(reason:"unresolved input or unsupported expression") unless type
  file = "#{out}/sig/#{r[:file]}"
  text = File.read(file)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],r[:decl].delete_suffix("untyped")+type)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  meta.merge(result:type)
end
p ledger.filter_map { [_1[:key].last,_1[:result]] if _1[:result] }
p [Inventory.summary(rows),Inventory.summary(Inventory.measure(app,"#{out}/sig"))]
File.write("#{out}/contexts-proof.json",JSON.pretty_generate({ledger:,verified:false,
  assumes:"stable direct target and parameter binding, native Data update, ordinary SQL and adapter projection on normal completion; no premise on unknown callers"}))
