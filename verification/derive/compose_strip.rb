# frozen_string_literal: true
# Remove every target result before derivation. This control may only
# read the planned keys, never their desired result types.
require_relative "inventory"
require "fileutils"
require "rbconfig"
root,base,checked,out = ARGV
Dir.mkdir(out)
src = "#{out}/stripped"
FileUtils.cp_r(base,src)
idx = Inventory.index(base)
keys = JSON.parse(File.read("#{checked}/manifest.json")).fetch("plans").map { _1.values_at("owner","name") }
raise unless keys.uniq.size == 10
edits = keys.map do |owner,name|
  rows = idx.fetch(["::#{owner}",:instance,name.to_sym])
  raise unless rows.one? && rows.first.last.overloads.one?
  file,m = rows.first
  [file,m.overloads.first.method_type.type.return_type.location]
end
edits.group_by(&:first).each do |file,items|
  text = File.read("#{src}/#{file}")
  items.map(&:last).sort_by(&:start_pos).reverse_each { text[_1.start_pos..._1.end_pos] = "untyped" }
  RBS::Parser.parse_signature(text)
  File.write("#{src}/#{file}",text)
end
p stripped:Inventory.summary(Inventory.measure(root,src))
system(RbConfig.ruby,"#{__dir__}/compose.rb",root,src,"#{out}/rebuilt",exception:true)
def files(dir)
  Dir.glob("**/*.rbs",base:dir).to_h { [_1,Digest::SHA256.file("#{dir}/#{_1}").hexdigest] }
end
a,b = [checked,"#{out}/rebuilt"].map { files("#{_1}/sig") }
raise unless a == b && !a.empty?
puts "All #{a.size} RBS files identical after erasure"
