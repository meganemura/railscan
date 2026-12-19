require "sigfactory"
require "tmpdir"
require "fileutils"
source,overlay = ARGV
results = [false,true].map do |typed|
  Dir.mktmpdir do |root|
    %w[Steepfile app test sig].each { FileUtils.cp_r("#{source}/#{_1}",root) }
    if typed
      Dir.glob("**/*.rbs",base:overlay).each { |p| FileUtils.cp("#{overlay}/#{p}","#{root}/sig/sigfactory/#{p}") }
    end
    facts = Sigfactory::Facts.load("#{source}/.sigfactory/facts.json")
    p = Sigfactory::Project.new(root)
    p.reading(facts.libraries.loaded)
    found = p.diagnostics.map { |diag,_| diag.to_s.gsub(root,".") }
    raise p.failed.inspect unless p.failed.empty?
    found
  end
end
a,b = results
puts [a.size,b.size].inspect
puts JSON.pretty_generate(added:b-a,removed:a-b)
