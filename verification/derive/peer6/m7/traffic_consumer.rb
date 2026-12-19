require_relative "forward_catalog"
base,out = ARGV
candidate = pin("#{base}/candidate.rbs","07e90b07cc7f7e7c56dd583563c3b6ed8427e98abab2f224253a8dc6b8ebd9a3")
origin = RBS::Parser.parse_signature(candidate).last.select { |d| d.name.to_s == "::TrafficHelper" }
names = [:traffic_range,:current_activity]
members = origin.flat_map(&:members).select { |m| m.respond_to?(:name) && names.include?(m.name) }
raise unless members.map(&:name) == names
old = "module ::TrafficHelper\n"+members.map { |m| "  #{m.location.source}\n" }.join+"end\n"
fresh = pin("#{out}/traffic.rbs","3d2d00b476cb24a2c4ac27e85552a5a9eee95a6ee69a3747edd14a721d3dd053")
body = <<~RUBY
  t = TrafficHelper
  Probe.original(t.traffic_range)
  Probe.paired(t.traffic_range)
  Probe.ints(t.traffic_range)
  lo, hi = t.traffic_range
  Probe.integer(lo) if lo
  Probe.integer(hi) if lo
  Probe.integer(hi) if hi
  Probe.integer(lo) if hi
  Probe.integer(t.current_activity)
  Probe.integer(lo)
  Probe.integer(hi)
  Probe.text(t.current_activity)
  Probe.paired([nil,1])
  Probe.paired([1,nil])
RUBY
api = <<~RBS
  class Probe
    def self.original: ([Integer?, Integer?]) -> nil
    def self.paired: ([Integer, Integer] | [nil, nil]) -> nil
    def self.ints: ([Integer, Integer]) -> nil
    def self.integer: (Integer) -> nil
    def self.text: (String) -> nil
  end
RBS
table = {}
{"baseline"=>old,"paired"=>fresh}.each do |mode,sig|
  path = "#{out}/#{mode}"
  FileUtils.mkdir_p("#{path}/sig")
  File.write("#{path}/sig/test.rbs",sig+api)
  File.write("#{path}/Steepfile","target :sample do\n signature 'sig'\n check 'case.rb'\nend\n")
  File.write("#{path}/case.rb",body)
  log,status = Open3.capture2e("steep","check","-j","1",chdir:path)
  File.write("#{path}/log",log)
  raise log unless status.exitstatus == 1 && !log.match?(/^sig\//)
  a = log.scan(/^case\.rb:(\d+):\d+: \[(\w+)\]/).map { |n,s| [n.to_i,s] }
  raw,status = Open3.capture2("scarp","check","--jobs=1","--format=json","--calls",chdir:path)
  files = JSON.parse(raw).fetch("files")
  f = files.find { |x| x["path"] == "case.rb" }
  raise unless status.exitstatus == 1 && f["status"] == "typed" && f["unchecked"] == [] &&
    (files-[f]).all? { |x| x.fetch("diagnostics",[]).empty? }
  b = f["diagnostics"].map { |x| [x["start"]["line"],x["severity"]] }
  table[mode] = [a,b,f["calls"]]
  p [mode,a,b]
end
File.write("#{out}/consumers.json",JSON.generate(table))
%w[baseline paired].zip([[3,4,7,9,11,12,13,14,15],[4,7,9,11,12,13,14,15]]).each do |mode,lines|
  a,b,_ = table.fetch(mode)
  raise unless a.sort == b.sort && a.sort == lines.map { |n| [n,"error"] }
end
