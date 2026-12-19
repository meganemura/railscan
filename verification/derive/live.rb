# frozen_string_literal: true
require_relative "inventory"
require "fileutils"
require "open3"
root,dir,snapshot,out = ARGV
Dir.mkdir(out)
base = JSON.parse(File.read("#{dir}/bundle.json")).first
source = "#{dir}/keys/sig"
facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
required = facts.fetch("models").map do |model|
  key = model.fetch("primary_key")
  attrs = model.fetch("attributes").select { _1["name"] == key }
  raise unless attrs.one?
  {"owner"=>model.fetch("name"),"key"=>key,"codec"=>attrs.first.fetch("type"),
    "reader"=>"ActiveRecord::AttributeMethods::PrimaryKey"}
end
def check_view(base,required,live,src,dst)
  FileUtils.cp_r(src,dst)
  idx = Inventory.index(src)
  edits = []
  mirrors = []
  required.each do |q|
    name = "::#{q["owner"]}"
    mirror = ["#{name}::_Unsaved",:instance,:id]
    mirrors << [q["owner"],mirror] if idx.key?(mirror)
    next if live.select { _1["owner"] == q["owner"] } == [q]
    [[name,:instance,:id],mirror].each do |key|
      next if key == mirror && !idx.key?(key)
      entries = idx.fetch(key)
      raise unless entries.one? && entries.first.last.overloads.one?
      path,m = entries.first
      edits << [path,m.overloads.first.method_type.type.return_type.location]
    end
  end
  edits.group_by(&:first).each do |path,group|
    file = "#{dst}/#{path}"
    text = File.read(file)
    group.map(&:last).sort_by(&:start_pos).reverse_each { text[_1.start_pos..._1.end_pos] = "untyped" }
    RBS::Parser.parse_signature(text)
    File.write(file,text)
  end
  result = Inventory.index(dst)
  readers = required.map do |q|
    entries = result.fetch(["::#{q["owner"]}",:instance,:id])
    [q["owner"],entries.first.last.overloads.first.method_type.type.return_type.to_s]
  end
  copies = mirrors.map do |owner,key|
    [owner,result.fetch(key).first.last.overloads.first.method_type.type.return_type.to_s]
  end
  {base:base,required:required,observed:live,finalReaders:readers,mirrors:copies}
end
observed = JSON.parse(File.read(snapshot))
cases = [check_view(base,required,observed,source,"#{out}/actual")]
# Isolate synthetic mutations from the real boot comparison.
target = required.find { _1["owner"] == "Order" } or raise
rest = required - [target]
views = {"key"=>[target.merge("key"=>"other")],"reader"=>[target.merge("reader"=>"Override")],
  "codec"=>[target.merge("codec"=>"Other")],"missing"=>[],"duplicate"=>[target,target]}
views.each do |name,added|
  item = check_view(base,required,rest+added,source,"#{out}/#{name}")
  raise unless item[:finalReaders].reject { base["readers"].include?(_1) } == [["Order","untyped"]]
  cases << item << item.merge(finalReaders:base["readers"])
  cases << item.merge(mirrors:item[:mirrors].map { |k,t| [k,k=="Order" ? base["readers"].to_h.fetch(k) : t] })
end
file = "#{out}/live.json"
File.write(file,JSON.generate(cases))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",file,"live")
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]+[true,false,false]*views.size
File.write("#{out}/audit.log",log)
p cases.first[:finalReaders]
