require "json"
require "tmpdir"
require "rbconfig"
Dir.mktmpdir do |tmp|
  probe=lambda do |hold|
    out=File.join(tmp,hold)
    raise unless system({"HOLD"=>hold},RbConfig.ruby,File.join(__dir__,"wb_role_family.rb"),*ARGV,out)
    [JSON.parse(File.read(out+".family")).fetch("ledger"),JSON.parse(File.read(out+".json")).fetch("rows")]
  end
  ledger,rows=probe.call("none")
  raise unless ledger.size==12
  {
    "Leaf.id_reader"=>[9,false],
    "Edit.Page.query"=>[11,false],
    "Leaf.leafable_class.dispatch"=>[10,true],
    "Edit.leafable_class.dispatch"=>[10,false],
    "constantize"=>[8,true],
    "stable_types"=>[10,false]
  }.each do |key,(count,reopens)|
    remaining,entries=probe.call(key)
    raise key unless remaining.size==count && remaining==ledger.reject{|_,v|v.fetch("deps").include?(key)}
    raise key unless reopens ? entries.all?{|r|r["candidates"].size==3} : entries==rows
  end
end
