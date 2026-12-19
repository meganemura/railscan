require "json"
require "tmpdir"
require "fileutils"
ledger,baseline,run = ARGV
restore = JSON.parse(File.read(ledger)).fetch("restored").map(&:last)
expected = JSON.parse(File.read("#{baseline}/changes.json"))["added"].select { _1[2] == "Ruby::UnresolvedOverloading" }
source = Dir.glob("#{run}/check.*").max_by { File.mtime(_1) }
Dir.mktmpdir do |tmp|
  %w[Steepfile app sig].each { FileUtils.cp_r("#{source}/#{_1}",tmp) }
  expected.each do |path,start,_,_|
    file = "#{tmp}/#{path}"
    lines = File.readlines(file)
    line = lines.fetch(start["line"]-1)
    raise line unless line.sub!(/\b(?:#{restore.join("|")})\b/,"params")
    File.write(file,lines.join)
  end
  system(ENV.fetch("SCARP_EXECUTABLE"),"check","--format=json","--calls","--output=negative.json",chdir:tmp)
  raise unless [0,1].include?($?.exitstatus)
  files = JSON.parse(File.read("#{tmp}/negative.json")).fetch("files")
  matches = expected.map do |path,start,code,_|
    file = files.find { _1["path"] == path }
    calls = file.fetch("calls").select { _1.dig("start","line") == start["line"] }
    raise unless calls.any? { _1["method_name"] == "params" && _1["return_type"] == "::ActionController::Parameters" }
    [path,start,file["diagnostics"].any? { _1["code"] == code && _1["start"] == start }]
  end
  p [matches.size,matches.count(&:last)]
  File.write("#{run}/negative.json",JSON.pretty_generate(matches))
  raise unless matches.all?(&:last)
end
