require_relative "nullable_projection"
prior,out=ARGV
raw=JSON.parse(pin("#{prior}/raw.json","b7fa90b1ecc8e31def0eac0755dc312572045057079b02420d15f1c510b1b75d"))
db=JSON.parse(pin("#{prior}/db.json","8791ed5df3cd53559c077899ca7062a1b46e383d135b3eb5824b7958a9d00c87"))
pin("#{prior}/sig/oauth_json_value.rbs","e32ffdbe0195a389f2d73b85e6e1ddfa977c25d12a48cbae562d84010f6c109e")
doc="::oauth_json_value"
ledger=raw.select{|r|r["hold"]}.flat_map do |r|
  owner=r.fetch("owner")
  m=db.fetch(db.index{|d|d["owner"]==owner && d["name"]==r["db"]})
  raise unless m["adapter"]=="json"
  field=m["fact"]["name"]
  single=[field]+%w[was previously_was before_last_save in_database before_type_cast].map{|x|"#{field}_#{x}"}
  pair=["saved_change_to_#{field}"]+%w[change previous_change change_to_be_saved].map{|x|"#{field}_#{x}"}
  (single+pair).map do |name|
    row={owner:,name:,db:r["db"]}
    case owner
    when "::Account","::Oauth::Client"
      row.merge(result:single.include?(name) ? doc : "[ #{doc}, #{doc} ]?",
        requires:"ordinary JSON trees including all aliases, no temporal coercion, standard dirty snapshots")
    when "::ActiveStorage::Blob"
      row.merge(hold:"store permits Symbol keys and external metadata")
    else raise owner
    end
  end
end
Dir.mkdir(out)
FileUtils.cp_r("#{prior}/.",out)
todo=ledger.select{|x|x[:result]}
check(out,todo,true)
check(out,todo,false,nullable:false)
FileUtils.cp("#{__dir__}/DatedDocument.lean",out)
FileUtils.cp("#{__dir__}/DocumentHistory.lean",out)
Dir.chdir(out) do
  abort unless system("lean","-o","DatedDocument.olean","DatedDocument.lean")
  abort unless system({"LEAN_PATH"=>Dir.pwd},"lean","DocumentHistory.lean")
end
File.write("#{out}/history.json",JSON.generate(ledger))
p [todo.size,ledger.size]
