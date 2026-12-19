require "json"
require "tmpdir"
require "open3"
root,src = ARGV
Dir.mktmpdir do |d|
  %w[candidate.rbs actual.json].each { File.write("#{d}/#{_1}",File.read("#{src}/#{_1}")) }
  [41,86,228].each do |i|
    data = JSON.parse(File.read("#{src}/exits.json"))
    paths = JSON.parse(File.read("#{src}/paths.json"))
    k = data["plans"].index { _1["slot"] == i }
    p = data["plans"].fetch(k)
    case i
    when 41 then p["early"].delete("redirect")
    when 86 then p["handlers"].shift
    when 228 then p["registrations"].shift
    end
    paths[k] = p.slice("early","handlers")
    File.write("#{d}/paths.json",JSON.generate(paths))
    File.write("#{d}/exits.json",JSON.generate(data))
    log,ok = Open3.capture2e(RbConfig.ruby,"#{__dir__}/format_check.rb",root,d)
    raise log unless !ok.success? && log.include?({41=>"early 41",86=>"registration 86",228=>"all registrations 228"}.fetch(i))
  end
end
puts "3 path deletions rejected"
