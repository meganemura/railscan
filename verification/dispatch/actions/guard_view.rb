require "sigfactory"
require "sigfactory/scarp_project"
require "scarp"
require "prism"
require "tmpdir"
require "fileutils"
require "digest"
source,initial,gate = ARGV
folder = Dir.glob("#{source}/check.*").max_by { File.mtime(_1) }
proofs = JSON.parse(File.read("#{initial}/correlation.json"))
paths = proofs.map { _1["file"] }.uniq
def measure(dir,paths)
  [Sigfactory::Project,Sigfactory::ScarpProject].map do |klass|
    project = klass.new(dir)
    files = project.call_files(paths)
    raise unless project.failed.empty? && files.all? { _1["calls"] }
    diag = files.flat_map { |f| f["diagnostics"].map { |d| [f["path"],d["start"],d["code"]] } }
    calls = files.flat_map { |f| f["calls"].map { |c| [[f["path"],c["start"],c["end"],c["method_name"]],c.values_at("method_decls","return_type")] } }
    {diag:,calls:}
  end
end
Dir.mktmpdir do |dir|
  %w[app sig Steepfile].each { FileUtils.cp_r("#{folder}/#{_1}",dir) }
  before = measure(dir,paths)
  # Restore only the withheld nullable lookup. Keep the other holds.
  entries = JSON.parse(File.read(gate+".json")).fetch("added")
  selected = entries.select { |e| proofs.any? { _1["lookup"] == e["name"] } }
  raise unless selected.one?
  file = selected.first.fetch("file")
  FileUtils.cp("#{gate}/#{file}","#{dir}/sig/sigfactory/#{file}")
  plain = measure(dir,paths)
  proofs.group_by { _1["file"] }.each do |path,rows|
    text = File.binread("#{dir}/#{path}")
    raise unless rows.all? { _1["sha"] == Digest::SHA256.hexdigest(text) }
    rows.uniq { _1["path"][2] }.sort_by { -_1["path"][2] }.each do |r|
      pos = r["path"][2]
      raise unless text[pos,r["error"].size] == r["error"]
      text.insert(pos+r["error"].size," || !"+r["local"])
    end
    raise unless Prism.parse(text).success?
    File.binwrite("#{dir}/#{path}",text)
  end
  view = measure(dir,paths)
  before.zip(plain,view).each do |b,p,v|
    old = b[:calls].to_h
    cur = v[:calls].to_h
    lost = old.keys.select { |k| old[k].first&.any? && old[k].first != cur[k]&.first }
    raise unless b[:diag].tally == v[:diag].tally && lost.empty?
    raise unless (p[:diag]-b[:diag]).map { |f,s,c| [f,s["line"],c] }.sort ==
      proofs.map { |r| [r["file"],r["line"],"Ruby::NoMethod"] }.sort
    puts [b[:diag].size,p[:diag].size,v[:diag].size,lost.size,(v[:diag]-b[:diag]).take(3)].inspect
  end
  File.write("#{source}/view.json",JSON.pretty_generate({before:,plain:,view:}))
end
