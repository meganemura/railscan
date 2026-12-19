require "prism"
require "json"
require "digest"
require "rbs"
root,upstream,dispatch=ARGV
rows=JSON.parse(File.read(dispatch))["rows"]
proposals=rows.select { _1["dependencies"] }
raise unless rows.size==262 && proposals.size==53
signatures=Dir.glob("#{upstream}/*.rbs").flat_map do |path|
  RBS::Parser.parse_signature(File.read(path)).last.flat_map do |decl|
    next [] unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).map do |m|
      ["::"+decl.name.to_s.delete_prefix("::"),m.kind.to_s,m.name.to_s]
    end
  end
end
shared=proposals.select { signatures.include?(_1.values_at("owner","kind","name")) }
ledger=JSON.parse(File.read("#{upstream}/ledger.json"))
calls=ledger.fetch("rows").filter_map do |r|
  site=r["site"]
  next unless r["kind"]=="calculation" && site["path"].start_with?("app/controllers/")
  src=File.binread("#{root}/#{site['path']}")
  raise unless Digest::SHA256.hexdigest(src)==site["sha"]
  tree=Prism.parse(src).value
  matches=[]
  tree.breadth_first_search do |n|
    if Prism::DefNode === n && n.location.start_offset<=site["offset"] && n.location.end_offset>site["offset"]
      matches<<n
    end
    false
  end
  raise unless matches.one?
  key=[site["path"],site["sha"],matches.first.name_loc.start_offset]
  found=rows.select { _1.values_at("path","sha","byte")==key }
  raise unless found.one?
  defn=found.first
  {site:,expression:r["expression"],type:r["type"],definition:key,method:defn["name"],proposal:defn["dependencies"],status:defn["status"]}
end
puts JSON.pretty_generate({mode:ledger["mode"],shared:,calls:,verified:false,
  note:"Declaration overlap only. A nested call is not a method return. Rerun after upstream inference."})
