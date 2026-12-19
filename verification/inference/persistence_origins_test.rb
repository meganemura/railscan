# frozen_string_literal: true
require_relative "persistence_origins"
api = PersistenceOrigins.contracts(ARGV.fetch(0))
def assume(row,api,models,blocks:false)
  item = PersistenceOrigins.candidate(row,api,models) or return
  edge = {item:,complete:true,dependencies:["model hierarchy and exact receiver construction, ordinary AR dispatch and no method replacement",*item[:contract][:assumed]]}
  raise if PersistenceOrigins.solve(row,api,models,{})
  PersistenceOrigins.solve(row,api,models,{item[:site]=>edge},blocks:)
end
def demo(body,api)
  row = NormalTailGraph.index({"demo"=>"class Record; def run; #{body}; end; end"}).values.first
  assume(row,api,["Record"])
end
raise unless demo("save!",api)[:types] == ["true","nil"]
raise unless demo("return false if absent; m = Record.new; m.save!",api)[:types] == ["true","nil","false"]
["m = other; m.save!", "m = Record.new; m = other if flag; m.save!",
 "m = Record.new; m.save! { break 1 }", "return external if bad; save!", "save! rescue :failed"].each do |src|
  raise src if demo(src,api)
end
if ARGV[1]
  files = Dir["#{ARGV[1]}/app/**/*.rb"].to_h { |p| [p,File.read(p)] }
  rows = NormalTailGraph.index(files)
  models = files.values.flat_map { |s| Prism.parse(s).value.statements.body.grep(Prism::ClassNode).select { |n| n.superclass&.slice == "ApplicationRecord" }.map { _1.constant_path.slice } }
  proofs = rows.values.filter_map { |r| assume(r,api,models) }
  expanded = rows.values.filter_map { |r| assume(r,api,models,blocks:true) }
  p [proofs.size,expanded.size,expanded.map { _1[:key] }-proofs.map { _1[:key] }]
  rows.each_value do |row|
    body = row[:fn].body
    next unless Prism::StatementsNode === body && RecordReuse.plain?(body.body.last,:save!)
    next if proofs.any? { _1[:key] == row[:key] }
    p [row[:key],PersistenceOrigins.candidate(row,api,models)&.fetch(:receiver)]
  end
  p proofs.group_by { _1[:edge][:item][:site].last }.transform_values(&:size)
  p proofs.group_by { _1[:edge][:item][:receiver][:via] }.transform_values(&:size)
end
