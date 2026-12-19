require "json"
require "digest"
require "open3"
root,out,split = ARGV
projected = File.read("#{split}/kw.json")
raise unless Digest::SHA256.hexdigest(projected) == "8b8324a24ea9799fac44c96b788974de40e668361079f48245e988d5b5df9482"
split_methods = JSON.parse(projected).group_by { |r| r.fetch("name") }.transform_values do |group|
  unique = group.map { |r| r.fetch("decoded") }.uniq
  raise unless unique.one? && unique.first.one?
  unique.first.first
end
raw = File.read("#{root}/kw.json")
raise unless Digest::SHA256.hexdigest(raw) == "cab756196414800192072114f3b285e63c25f3b18de4aa0c637c4d5c6b16871e"
methods = JSON.parse(raw).group_by { |r| r.fetch("name") }.transform_values do |group|
  pairs = group.map { |r| r.fetch("decoded") }.uniq
  raise unless pairs.one?
  pairs.first
end
args = {"house_toolbar_button"=>['"bold"'], "house_toolbar_file_upload_button"=>[],
  "leaf_nav_tag"=>["Leaf.new"],"leaf_item_tag"=>["Leaf.new"],"book_part_create_button"=>["Book.new","Page"]}
tests = []
args.each do |name,pos|
  [[],["**{}"],["data: 1"],["**opts"],["title: 1"],["title: 'a'"],["data: {x: true}","id: 'a'"],["data: false","title: 'a'"],["**{a: 1,b: nil}"],["**{id: 'x'}"]].each do |kw|
    tests << "s.#{name}(#{(pos+kw).join(', ')})"
  end
  tests << "s.#{name}(#{(pos+['42']).join(', ')})"
  tests << "s.#{name}(#{pos.join(', ')}) { 'ok' }"
  tests << "s.#{name}(#{pos.join(', ')}) { 42 }"
end
Dir.mkdir(out)
results = {}
%w[old pair narrow reversed generic split].each do |mode|
  path = "#{out}/#{mode}"
  Dir.mkdir(path)
  Dir.mkdir("#{path}/sig")
  File.write("#{path}/Steepfile","target :sample do\n signature 'sig'\n check 'case.rb'\nend\n")
  File.write("#{path}/case.rb",(["s = Sample.new","opts = {data: 1}"]+tests).join("\n")+"\n")
  sig = %w[Book Page Picture Section Leaf].map { |n| "class #{n}\nend\n" }.join
  sig << "module ActiveSupport\n class SafeBuffer < String\n end\nend\nmodule ActionView\n module Helpers\n  module TagHelper\n   class TagBuilder\n   end\n  end\n end\nend\nclass Sample\n"
  methods.each do |name,pair|
    generic = "[K] " + pair.last.sub("**untyped","**K")
    branch = {"old"=>pair.last,"split"=>split_methods.fetch(name),"reversed"=>pair.reverse.join("\n    | "),"generic"=>generic,"narrow"=>pair.first,"pair"=>pair.join("\n    | ")}.fetch(mode)
    sig << "  def #{name}: #{branch}\n"
  end
  File.write("#{path}/sig/sample.rbs",sig+"end\n")
  log,status = Open3.capture2e("steep","check","-j","1",chdir:path)
  File.write("#{path}/log",log)
  raise log unless status.exitstatus == 1 && !log.match?(/^sig\//)
  lines = log.scan(/^case\.rb:(\d+):\d+: \[(\w+)\]/).map { |n,sev| [n.to_i,sev] }
  raise log if lines.empty?
  json,status = Open3.capture2("scarp","check","--jobs=1","--format=json",chdir:path)
  files = JSON.parse(json).fetch("files")
  f = files.find { |x| x["path"] == "case.rb" }
  raise unless status.exitstatus == 1 && f["status"] == "typed" && f["unchecked"] == [] &&
    (files-[f]).all? { |x| x.fetch("diagnostics",[]).empty? }
  other = f.fetch("diagnostics").map { |x| [x.fetch("start").fetch("line"),x.fetch("severity")] }
  results[mode] = [lines.sort,other.sort]
  p [mode,lines.size,other.size,lines.sort == other.sort]
end
File.write("#{out}/compare.json",JSON.generate([tests,results]))
raise unless results.values.all? { |a,b| a == b } && results["split"] == results["old"]
