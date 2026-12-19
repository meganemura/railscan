require "sigfactory"
require "tmpdir"
require "fileutils"
require "json"
require "digest"
run,full,overlay,out=ARGV
files=JSON.parse(File.read("#{run}/sources.json"))
facts=JSON.parse(File.read("#{full}/facts.json"))
raise unless files==facts["inputs"]["files"].select { |k,v| k.end_with?(".rb") && k!="config/sigfactory.rb" }
["before","after"].each do |mode|
  next if ENV["MODE"] && ENV["MODE"]!=mode
  Dir.mktmpdir do |dir|
    FileUtils.cp_r("#{full}/sig",dir)
    FileUtils.cp_r("#{overlay}/.",dir+"/sig/sigfactory") if mode=="after"
    FileUtils.cp("#{run}/Steepfile",dir)
    files.each do |path,sha|
      raise path unless Digest::SHA256.file("#{run}/#{path}").hexdigest==sha
      FileUtils.mkdir_p(File.dirname("#{dir}/#{path}"))
      FileUtils.cp("#{run}/#{path}","#{dir}/#{path}")
    end
    project=Sigfactory::Project.new(dir)
    rows=project.call_files(files.keys)
    failed=project.failed.dup
    raise unless (rows.map { _1["path"] } | failed.keys).sort==files.keys.sort
    rows.each { _1["kind"]="ruby" }
    File.write("#{out}-#{mode}.json",JSON.generate({files:rows,failed:failed}))
    p failed
    p [mode,rows.size,rows.sum { _1["diagnostics"].size },rows.sum { _1["calls"].size }]
  end
end
