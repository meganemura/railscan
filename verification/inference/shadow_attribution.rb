# frozen_string_literal: true
require "test_helper"
require_relative "shadow_independence"
require_relative "selector_replay"
Sigfactory::PlainShadows.prepend(SelectorReplay::Overlay) if ENV["ASSUME_CLOSED"]

# Observe the final pass without changing any decision or reason.
if ENV["HOST_WITNESS"]
  require "factory_bot"
  require_relative "dynamic_host"
  Sigfactory::PlainShadows.prepend(DynamicHost::Overlay)
end
module ShadowAttribution
  def affected(rows,calls)
    reasons,lines = super
    ledger = rows.map do |row|
      {owner:row.owner,name:row.name,singleton:row.singleton,path:row.path,line:row.line,
        reason:reasons[[row.path,row.line]],body:row.body}
    end
    File.write(".shadow-attribution",JSON.generate(ledger))
    [reasons,lines]
  end
end
Sigfactory::PlainShadows.prepend(ShadowAttribution)
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,"lib"))
  File.write(File.join(root,"probe.gemspec"),"Gem::Specification.new { |s| s.name = 'probe' }")
  sources = {}
  ARGV.each do |path|
    file = "lib/"+File.basename(path)
    raise if sources.key?(file)
    FileUtils.cp(path,File.join(root,file))
    sources[file] = ShadowIndependence.scan(path)
  end
  ARGV.clear
  status,_,err = Shop.sigfactory(root,"init")
  raise err unless status.zero?
  File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
  status,_,err = Shop.sigfactory(root,"rbs")
  raise err unless status.zero?
  rows = JSON.parse(File.read(File.join(root,".sigfactory/results.json"))).fetch("methods")
  ledger = JSON.parse(File.read(File.join(root,".shadow-attribution")))
  evidence = ledger.filter_map do |r|
    next unless r["reason"]
    matches = sources.fetch(r["path"]).select { _1[:line] == r["line"] && _1[:name].to_s == r["name"] }
    next unless matches.one? && matches.first[:proof]
    target = rows.select { _1.values_at("owner","name","singleton") == r.values_at("owner","name","singleton") }
    next unless target.one? && !target.first["type"] && target.first["reason"] == r["reason"]
    r.merge(origin:matches.first)
  end
  File.write(ENV["EXPORT_ROWS"],JSON.generate(rows)) if ENV["EXPORT_ROWS"]
  puts JSON.generate(total:rows.size,typed:rows.count { _1["type"] },held:rows.count { _1["reason"].to_s.include?("may replace") },candidates:evidence.size)
  evidence.each { puts JSON.generate(_1) }
end
