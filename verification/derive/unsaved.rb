# frozen_string_literal: true
require_relative "inventory"
require "fileutils"

source,proof,dest = ARGV
idx = Inventory.index(source)
plans = JSON.parse(File.read(proof)).fetch("evidence").select { _1["rule"] == "1523 persisted reader" }
Dir.mkdir(dest)
FileUtils.cp_r(source,"#{dest}/sig")
plans.group_by { _1.fetch("attr").fetch("model") }.each do |model,group|
  owner = "::#{model}"
  files = group.map do |plan|
    column = plan["attr"]["column"]
    ds = idx[[owner,:instance,column.to_sym]]
    raise column unless ds.one? && ds.first.last.overloads.one? &&
      ds.first.last.overloads.first.method_type.type.return_type.to_s == plan["type"]
    ds.first.first
  end.uniq
  raise model unless files.one?
  file = "#{dest}/sig/#{files.first}"
  text = File.read(file)
  header = "interface #{owner}::_Unsaved\n"
  raise model unless text.lines.count(header) == 1
  methods = group.map do |plan|
    reader = plan.fetch("attr").fetch("column")
    raise reader unless reader.match?(/\A\w+\z/) && idx[["#{owner}::_Unsaved",:instance,reader.to_sym]].empty?
    plan["unsaved"] = plan.fetch("type").delete_suffix("?")+"?"
    "  def #{reader}: () -> #{plan["unsaved"]}\n"
  end
  text.sub!(header,header+methods.join)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
end
File.write("#{dest}/profiles.json",JSON.pretty_generate({plans:plans,confirmed:false,
  requires:["new returns model & _Unsaved","all unsaved writes cast to registered class or nil",
    "persisted reads use DB codec without subsequent writes"],revoke:"rebuild from base on any changed premise"}))
