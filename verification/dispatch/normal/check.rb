require "sigfactory"
require "fileutils"
require "tmpdir"
source = ARGV.fetch(0)
probe = if File.exist?("#{source}/chain.json")
  "DeliveryStatus.delivered?('hit').unavailable_probe\n"
else
  JSON.parse(File.read("#{source}/boot.json")).map do |r|
    "#{r['name']}.lookup!('hit').unavailable_probe\n#{r['name']}.optional('absent').id\n"
  end.join
end
results = [false,true].map do |typed|
  Dir.mktmpdir do |root|
    %w[Steepfile app test sig].each { FileUtils.cp_r("#{source}/#{_1}",root) }
    FileUtils.cp(Dir["#{source}/conditional/*.rbs"],"#{root}/sig/sigfactory") if typed
    File.write("#{root}/app/sentinel.rb",probe)
    facts = Sigfactory::Facts.load("#{source}/.sigfactory/facts.json")
    p = Sigfactory::Project.new(root)
    p.reading(facts.libraries.loaded)
    found = p.diagnostics.map { |diag,_| diag.to_s.gsub(root,".") }
    raise p.failed.inspect unless p.failed.empty?
    found.partition { _1.include?("sentinel.rb") }
  end
end
a,b = results
puts [a.map(&:size),b.map(&:size),(b.last-a.last).size,(a.last-b.last).size].inspect
puts b.first.first.to_s[0,250]
raise unless a.last == b.last && a.first.empty? && b.first.size == probe.lines.size
