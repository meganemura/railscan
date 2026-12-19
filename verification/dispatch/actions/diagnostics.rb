require "sigfactory"
require "tmpdir"
require "fileutils"
source = ARGV.fetch(0)
reports = %w[base conditional api held].to_h do |stage|
  Dir.mktmpdir do |root|
    %w[Steepfile app test sig].each { FileUtils.cp_r("#{source}/#{_1}",root) }
    unless stage == "base"
      dir = "#{source}/#{stage}"
      Dir.glob("**/*.rbs",base:dir).each { |p| FileUtils.cp("#{dir}/#{p}","#{root}/sig/sigfactory/#{p}") }
    end
    facts = Sigfactory::Facts.load("#{source}/.sigfactory/facts.json")
    p = Sigfactory::Project.new(root)
    p.reading(facts.libraries.loaded)
    found = p.diagnostics.map { |diag,_| diag.to_s.gsub(root,".") }.sort
    raise p.failed.inspect unless p.failed.empty?
    [stage,found]
  end
end
File.write("#{source}/diagnostics.json",JSON.pretty_generate(reports))
puts reports.transform_values(&:size).inspect
raise unless reports["base"] == reports["held"]
