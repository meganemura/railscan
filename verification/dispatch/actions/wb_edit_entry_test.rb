require "json"
require "tmpdir"
require "rbconfig"
Dir.mktmpdir do |tmp|
  probe=lambda do |hold|
    out=File.join(tmp,hold)
    raise unless system({"HOLD"=>hold},RbConfig.ruby,File.join(__dir__,"wb_edit_entry.rb"),*ARGV,out)
    JSON.parse(File.read(out+".json"))
  end
  baseline=probe.call("none")
  names=%w[Page Section Picture]
  rows=baseline.fetch("rows")
  raise unless rows.size==6 && baseline.fetch("changes").size==3
  rows.each_slice(2).zip(names).each do |(open,linked),name|
    raise unless open["candidates"]==names && linked["candidates"]==[name]
    raise unless open["controller"]==linked["controller"] && open["controller"]=="::#{name}sController"
  end
  raise unless rows.first.fetch("field_paths").values.count{|path|path.last=="NoMethodError"}==2
  baseline.fetch("join").each do |key|
    variant=probe.call(key)
    raise unless variant.fetch("rows").all?{|row|row["candidates"]==names}
    remaining=baseline["changes"].reject{|_,(_,deps)|deps.include?(key)}
    remaining.delete("leafable_name") if key=="Leaf.leafable_class.dispatch" || key=="Leaf.leafable_name.dispatch"
    remaining.delete("leafable_class") if key=="Leaf.leafable_class.dispatch"
    raise unless variant["changes"]==remaining
  end
  raise unless probe.call("stable_types")["rows"]==rows
  puts "checked #{baseline["join"].size} withdrawals and independent list premise"
end
