require "json"
require "digest"
require "open3"
root,base,out = ARGV
raw = File.read("#{root}/links.json")
raise unless Digest::SHA256.hexdigest(raw) == "1a6085b0d63781dfa40637742599cd4219155b0bbdc16938edce9beda1f7a8a1"
methods = JSON.parse(raw).select { |r| r["host"] == r["owner"] }
args = ["","'bold'","","Page.new, :body, toolbar: 'bar', required: true, autofocus: false, class: 'md'",
        "nil","'a', 'b', 'c'","Leaf.new","Leaf.new"]
tests = ["s = Sample.new"]
methods.zip(args).each do |row,arg|
  call = "s.#{row.fetch('name')}(#{arg})"
  tests.concat(["s.text(#{call})","s.buffer(#{call})","s.number(#{call})"])
  if row["prior"].include?("?{")
    tests << "s.buffer(#{call} { 'x' })"
    tests << "s.buffer(#{call} { break 42 })"
  end
end
Dir.mkdir(out)
table = {}
%w[prior decoded].each do |mode|
  dir = "#{out}/#{mode}"
  Dir.mkdir(dir)
  Dir.mkdir("#{dir}/sig")
  shell = File.read("#{base}/sig/sample.rbs").split("class Sample\n").first
  File.write("#{dir}/Steepfile",File.read("#{base}/Steepfile"))
  sig = shell+"class Sample\n  def text: (String) -> nil\n  def buffer: (ActiveSupport::SafeBuffer) -> nil\n  def number: (Integer) -> nil\n"
  methods.each { |row| sig << "  def #{row.fetch('name')}: #{row.fetch(mode)}\n" }
  File.write("#{dir}/sig/sample.rbs",sig+"end\n")
  File.write("#{dir}/case.rb",tests.join("\n")+"\n")
  log,ok = Open3.capture2e("steep","check","-j","1",chdir:dir)
  File.write("#{dir}/log",log)
  raise log unless ok.exitstatus == 1 && !log.match?(/^sig\//)
  steep = log.scan(/^case\.rb:(\d+):\d+: \[(\w+)\]/).map { |n,s| [n.to_i,s] }
  js,ok = Open3.capture2("scarp","check","--format=json","--jobs=1","--calls",chdir:dir)
  raise unless ok.exitstatus == 1
  files = JSON.parse(js).fetch("files")
  f = files.find { |x| x["path"] == "case.rb" }
  raise unless f["status"] == "typed" && f["unchecked"] == [] && (files-[f]).all? { |x| x.fetch("diagnostics",[]).empty? }
  scarp = f.fetch("diagnostics").map { |x| [x["start"]["line"],x["severity"]] }
  p [mode,steep.size,scarp.size,steep.sort==scarp.sort]
  table[mode] = [steep,scarp,f["calls"]]
end
File.write("#{out}/results.json",JSON.generate([tests,table]))
