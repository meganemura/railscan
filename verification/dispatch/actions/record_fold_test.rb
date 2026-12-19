require_relative "record_fold"

path,ledger,facts=ARGV
src=File.read(path)
rows=JSON.parse(File.read(ledger))["rows"].select { _1["site"].first=="app/models/vote.rb" }
raise unless rows.all? { _1["site"][1]==Digest::SHA256.hexdigest(src) }
model=JSON.parse(File.read(facts))["models"].find { _1["name"]=="Vote" }
index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
# Mutate outside dispatch spans or keep widths. Deliberately retain original
# dispatch evidence here to test structural rejection independently of SHA.
check=lambda do |source|
  tree=Prism.parse(source)
  raise unless tree.success?
  AssociationGuard.nodes(tree.value,Prism::DefNode).filter_map do |fn|
    fn.name if RecordFold.fold(fn,index,"::Vote",model)
  end
end
baseline=check.call(src)
raise unless baseline.size==3
[
  ["votes = {}", "votes = {}; leak(votes)",0],
  ["votes[v.story_id]", "alias_hash = votes; votes[v.story_id]",0],
  [/memo\[v.story_id\].*$/, nil,1],
  [":comment_id, :vote, :reason",":comment_id, :vote, :absent",2]
].each do |before,after,i|
  changed=src.sub(before) { |s| after || s+"; break nil" }
  raise before unless check.call(changed)==baseline-[baseline.fetch(i)]
end
puts "3 folds; 4 single withdrawals"
