# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")

app,out,transport,product,scope,columns,relay,data,wide = ARGV
Dir.mkdir(out)
src = "#{app}/sig/sigfactory"
base = "#{out}/base"
FileUtils.cp_r("#{transport}/operation",base)
ledger = []
inputs = {
  product=>%w[key_export],scope=>%w[scope_export],columns=>%w[column_export],
  relay=>%w[storage_export relay_export],data=>%w[address_export],wide=>%w[wide_export]
}
inputs.each do |prior,names|
  previous = "#{prior}/appcopy"
  %w[app test sig/sigfactory].each do |tree|
    Dir["#{previous}/#{tree}/**/*"].select { File.file?(_1) }.each do |path|
      local = path.delete_prefix(previous+"/")
      raise "drift: #{local}" unless FileUtils.compare_file(path,"#{app}/#{local}")
    end
  end
  names.each do |name|
    file = "app/services/#{name}.rb"
    ledger << {prior:,file:,sha:Digest::SHA256.file("#{app}/#{file}").hexdigest}
  end
end
(inputs.values.flatten+["wide_value"]).each do |name|
  FileUtils.cp("#{src}/#{name}.rbs","#{base}/sig")
end
def overlay(out,stage,prev,dir,names)
  dest = "#{out}/#{stage}"
  FileUtils.cp_r("#{out}/#{prev}",dest)
  names.each do |name|
    FileUtils.cp("#{dir}/sig/#{name}.rbs","#{dest}/sig/#{name}.rbs")
  end
end
overlay(out,"product","base","#{product}/out/1",%w[conditional_factory typed_id typed_id/type key_export])
overlay(out,"scope","product","#{scope}/final",%w[scope_export active_record/base active_record/scoping/named/class_methods active_record/scoping/default/class_methods])
scopes = JSON.parse(File.read("#{scope}/final/scopes.json"))
scopes.fetch("bound").each do |m|
  candidates = Dir["#{scope}/final/sig/**/*.rbs"].select { File.read(_1).include?("class ::#{m.fetch("name")}::ActiveRecord_Relation <") }
  raise unless candidates.one?
  name = candidates.first.delete_prefix("#{scope}/final/sig/").delete_suffix(".rbs")
  FileUtils.cp("#{scope}/final/sig/#{name}.rbs","#{out}/scope/sig/#{name}.rbs")
end
overlay(out,"columns","scope","#{columns}/final",%w[column_export])
# Add only the literal clause prefix, preserving both parameterized
# scope modules and every existing overload in their original order.
old = Inventory.index("#{columns}/base/sig")
new_idx = Inventory.index("#{columns}/final/sig")
new_idx.each do |key,entries|
  next unless [:pick,:pluck].include?(key.last) && entries.one? && old[key].one?
  prev = old[key].first.last.location.source
  file,member = entries.first
  after = member.location.source
  next if prev == after
  path = "#{out}/columns/sig/#{file}"
  text = File.read(path)
  offset = text.index(prev)
  raise unless offset && after.end_with?(prev.split(": ",2).last)
  text[offset,prev.size] = after
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
overlay(out,"relay","columns","#{relay}/defaults",%w[storage_export relay_export])
overlay(out,"data","relay","#{data}/projected",%w[address_export])
overlay(out,"wide","data","#{wide}/output",%w[wide_export])
File.write("#{out}/ledger.json",JSON.pretty_generate({ledger:,verified:false,
  requires:"each experiment's original assumptions and no cross-experiment interference; compare all positions again"}))
%w[base product scope columns relay data wide].each { p [_1,Inventory.summary(Inventory.measure(app,"#{out}/#{_1}/sig"))] }
