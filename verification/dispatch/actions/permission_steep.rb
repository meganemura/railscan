require "sigfactory"
require "tmpdir"
require "fileutils"
run = ARGV.fetch(0)
folder = File.file?("#{run}/Steepfile") ? run : Dir.glob("#{run}/check.*").max_by { File.mtime(_1) }
def check(root)
  p = Sigfactory::Project.new(root)
  scope = ENV["CHECK_ALL_APP"] == "1" ? "app" : "app/controllers"
  files = p.call_files(Dir.glob("#{scope}/**/*.rb",base:root))
  raise p.failed.inspect unless p.failed.empty?
  raise files.map { _1["status"] }.tally.inspect unless files.all? { _1["calls"] }
  files
end
def diag(files)
  files.flat_map { |f| f["diagnostics"].map { |d| [f["path"],d["start"],d["code"],d["message"]] } }
end
def calls(files)
  files.flat_map { |f| f["calls"].map { |c| [[f["path"],c["start"],c["end"],c["method_name"]],c] } }.to_h
end
Dir.mktmpdir do |dir|
  %w[Steepfile app sig].each { FileUtils.cp_r("#{folder}/#{_1}",dir) }
  after = check(dir)
  ledger = JSON.parse(File.read("#{run}/negative.json"))
  ledger.each do |file,start,_|
    path = "#{dir}/#{file}"
    lines = File.readlines(path)
    raise unless lines.fetch(start["line"]-1).sub!(/\b\w+_params\b/,"params")
    File.write(path,lines.join)
  end
  neg = diag(check(dir))
  rejected = ledger.count { |file,start,_| neg.any? { |f,s,c,_| f == file && s == start && c == "Ruby::UnresolvedOverloading" } }
  FileUtils.cp_r("#{folder}/app/.",dir+"/app")
  original = ARGV.fetch(1)
  FileUtils.mv("#{dir}/sig","#{dir}/previous")
  FileUtils.cp_r("#{original}/full/sig",dir)
  before = check(dir)
  old,now = [before,after].map { diag(_1) }
  prev,cur = [before,after].map { calls(_1) }
  lost = prev.keys.select { |k| prev[k]["kind"] == "typed" && prev[k]["method_decls"] != cur.dig(k,"method_decls") }
  unless old.tally == now.tally && lost.empty? && rejected == ledger.size
    File.write("#{run}/steep_failure.json",JSON.pretty_generate({old:,now:,lost:,rejected:,neg:}))
  end
  raise unless old.tally == now.tally && lost.empty? && rejected == ledger.size
  p [run,old.size,now.size,(now-old).size,(old-now).size,prev.size,cur.size,lost.size,rejected,ledger.size]
  p (now-old).take(2)
  File.write("#{run}/#{ENV["CHECK_ALL_APP"] == "1" ? "steep_all" : "steep"}.json",JSON.pretty_generate({old:,now:,lost:,rejected:,neg:}))
end
