require "sigfactory"
require "json"

def checked(dir)
  project=Sigfactory::Project.new(dir)
  files=project.call_files(Dir.glob("app/**/*.rb",base:dir))
  raise unless project.failed.empty? && files.all? { _1["calls"] }
  files
end

def diagnostics(files)
  files.flat_map { |f| f["diagnostics"].map { |d| [f["path"],d["start"],d["code"],d["message"]] } }
end

base,probe=ARGV
old=JSON.parse(File.read("#{base}/steep_all.json")).fetch("now")
after=checked(probe)
now=diagnostics(after)
p [old.size,now.size,(now-old).take(3),(old-now).take(3)]
File.write("#{probe}/steep_probe.json",JSON.generate(after))
raise unless old.tally==now.tally
