require "json"
require "open3"
require "fileutils"
out=ARGV.fetch(0)
Dir.mkdir(out)
Dir.mkdir("#{out}/sig")
File.write("#{out}/Steepfile","target :sample do\n signature 'sig'\n library 'pathname'\n check 'case.rb'\nend\n")
File.write("#{out}/sig/test.rbs",<<~RBS)
  class Probe
    def self.items: () -> Array[String]
    def self.n: () -> untyped
    def self.s: (String?) -> void
    def self.a: (Array[String]) -> void
    def self.e: (Enumerator[Integer, Integer]) -> void
    def self.i: (Integer) -> void
    def self.b: (bool) -> void
  end
RBS
lines=[]
%w[first last sample].product(["","1","Probe.n"],%w[s a]).each do |name,n,sink|
  lines<<"Probe.#{sink}(Probe.items.#{name}(#{n}))"
end
lines+=["Probe.i(2.times {})","Probe.e(2.times {})","Probe.i(2.times)","Probe.e(2.times)",
        "Probe.b(require(Pathname.new('set')))","Time.new","Time.new(2024)","Time.new('2024-01-01 00:00:00', precision: 1)",
        "Kernel.loop","Kernel.loop { break 1 }"]
%w[first last sample].product(["*[]","*[1]","*Probe.n"],%w[s a]).each { |m,n,s| lines<<"Probe.#{s}(Probe.items.#{m}(#{n}))" }
File.write("#{out}/case.rb",lines.join("\n")+"\n")
log,status=Open3.capture2e("steep","check","-j","1",chdir:out)
File.write("#{out}/log",log)
raw,st=Open3.capture2("scarp","check","--jobs=1","--format=json","--calls",chdir:out)
File.write("#{out}/scarp.json",raw)
f=JSON.parse(raw).fetch("files").find { |x| x["path"]=="case.rb" }
p [status.exitstatus,st.exitstatus,log.scan(/^case\.rb:(\d+):\d+: \[(\w+)\]/),f["diagnostics"].map { |x| x["start"]["line"] }]
p f["calls"].first
expected=[2,3,5,8,9,11,14,15,17,20,21,23]
expected += [28,34,40].flat_map { |base| [2,3,3,4,5,6].map { |i| base+i } }
raise unless status.exitstatus==1 && st.exitstatus==1 && f.fetch("unchecked").empty?
raise unless log.scan(/^case\.rb:(\d+):\d+: \[error\]/).flatten.map(&:to_i)==expected
raise unless f.fetch("diagnostics").map{|x|x.fetch("start").fetch("line")}==expected
