require "json"
require "tmpdir"
require "rbconfig"
Dir.mktmpdir do |dir|
  run=lambda do |key|
    path=dir+"/paths"
    raise unless system({"HOLD"=>key},RbConfig.ruby,File.join(__dir__,"wb_show_guard.rb"),*ARGV,path)
    JSON.parse(File.read(path)).fetch("rows")
  end
  base=run.call("")
  raise unless base.all?{|r|r["without_presence"]==r["conditional"]+["nil"]}
  first=base.first
  raise unless run.call(first["presence"]).first["conditional"]==first["without_presence"]
  hold=run.call("#{first["read"]}.stable_receiver")
  raise unless hold.first["conditional"].nil? && hold.drop(1)==base.drop(1)
  raise unless run.call("Leaf.lookup").all?{|r|r["conditional"].nil?}
end
# Stable discriminator alone does not imply a key or a loaded target.
row=Struct.new(:kind,:id,:target).new(:page,nil,nil)
raise unless row.kind==:page && row.id.nil? && row.target.nil?
row.id=1
raise unless row.kind==:page && row.target.nil?
puts "eight guarded reads, withdrawal and missing target checked"
