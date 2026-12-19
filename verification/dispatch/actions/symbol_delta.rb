require "json"
require "digest"

# Research audit only. Require exact span, candidate and projected element.
symbols,proof,delta=ARGV.map { JSON.parse(File.read(_1)) }
raise unless symbols.fetch("boot")==proof.fetch("boot") && symbols.fetch("index")==proof.fetch("index")
raise unless %w[missing added errors_added errors_removed].all? { delta.fetch(_1).empty? }
matches=delta.fetch("drift").map do |site,a,b|
  raise unless site.last=="map" && a=={"kind"=>"typed","method_decls"=>["::Array#map"],"return_type"=>"::Array[untyped]"}
  entries=symbols.fetch("implicit").select do |r|
    e=r.fetch("edge")
    e && e.fetch("site").values_at(0,2,3,4)==site && e["candidates"]==a["method_decls"] &&
      e["original"]==a["return_type"] && r["candidate"] && r["holds"].empty?
  end
  raise site.inspect unless entries.one?
  entry=entries.first
  changes=proof.fetch("changes").select { |key,param,_| !param && key==entry["candidate"] }
  raise unless changes.one?
  raise unless b==a.merge("return_type"=>"::Array[#{changes.first.last}]")
  [entry["path"],entry["span"],entry["deps"].grep(/unsaved_interface/)]
end
p matches
