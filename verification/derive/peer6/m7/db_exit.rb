require_relative "forward_catalog"

require_relative "db_adapter"
prior,facts,out,app,rails=ARGV
adapter=DbAdapter.new(app,rails) if app
models=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["models"]
pin("#{prior}/ledger.json","b6a860f79c35f1223227dbee03831a59bc840aa1df74921a6871ab56788257ae")
codecs={
  "ActiveRecord::ConnectionAdapters::SQLite3Adapter::SQLite3Integer"=>["integer","::Integer"],
  "ActiveModel::Type::String"=>["text","::String"],
  "ActiveRecord::Type::Text"=>["text","::String"],
  "ActiveModel::Type::Float"=>["real","::Float"],
  "ActiveModel::Type::Boolean"=>["boolean","bool"],
  "ActiveRecord::AttributeMethods::TimeZoneConversion::TimeZoneConverter"=>["date","::ActiveSupport::TimeWithZone"]
}
tags={"::Integer"=>"int","::String"=>"str","bool"=>"flag","::Float"=>"float",
      "::Time"=>"time","::ActiveSupport::TimeWithZone"=>"zone"}
Dir.mkdir(out)
FileUtils.cp_r("#{prior}/.",out)
ledger=[]
proof=File.read("#{__dir__}/DbExit.lean")+"\nopen DbExit\n"
models.each do |model|
  owner="::"+model.fetch("name")
  model.fetch("attributes").each do |a|
    name=a.fetch("name")+"_for_database"
    row={owner:,name:,fact:a,rule:"canonical cast, valid cache, standard dispatch and serializer"}
    ledger<<row
    codec,read=codecs[a.fetch("type")]
    row.merge!(adapter.resolve(model,a)) if adapter && !codec
    next unless codec
    raise unless read==a.fetch("reads")
    row.merge!(codec:,result:codec=="date" ? "(#{read} | ::Time)?" : "#{read}?")
  end
end
raise unless ledger.size==161 && ledger.uniq{|r|r.values_at(:owner,:name)}.size==161
todo=ledger.select{|r|r[:result]}
require_relative "nullable_projection"
check(out,todo,true)
check(out,todo,false)
todo.each do |r|
  if r[:adapter]
    x,y={"enumOrdinal"=>%w[str int],"enumString"=>%w[str str],"json"=>%w[other str]}.fetch(r[:adapter])
    proof<<"example : Adapt .#{r[:codec]} .#{x} .#{y} := .#{r[:adapter]}\n"
  end
  ts=r.fetch(:read).map{|t|"."+tags.fetch(t)}
  proof<<"example : output .#{r[:codec]} = [.null, #{ts.join(", ")}] := by decide\n"
end
File.write("#{out}/DbRead.lean",proof)
abort unless system("lean","#{out}/DbRead.lean")
File.write("#{out}/db.json",JSON.generate(ledger))
p ledger.group_by{|r|r[:codec]}.transform_values(&:size)
