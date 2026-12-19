require "tmpdir"
require "json"
require "fileutils"
root,saved,prior,methods,run,original=ARGV
baseline=JSON.parse(File.read(original+".json"))
active=baseline["rows"].select { _1["type"] }
anchor=active.find { _1["visibility"]=="private" }
raise unless anchor && anchor["paths"].size>1
site=anchor["paths"].first.first
Dir.mktmpdir do |dir|
  FileUtils.cp("#{run}/sources.json",dir)
  FileUtils.cp("#{run}/before.json",dir)
  check=JSON.parse(File.read("#{run}/after.json"))
  calls=check["files"].find { _1["path"]==site.first }.fetch("calls")
  pos=calls.index { [_1.dig("start","line"),_1.dig("start","column"),_1["method_name"]]==site.values_at(1,2,5) }
  raise unless pos
  call=calls.delete_at(pos)
  File.write("#{dir}/after.json",JSON.generate(check))
  out="#{dir}/removed"
  system({"ASSUME_CLOSED"=>"1","REVOKE"=>"::ModNote.record_reparent!"},RbConfig.ruby,
    "#{__dir__}/argument_edges.rb",root,saved,prior,methods,dir,out,out:File::NULL,exception:true)
  after=JSON.parse(File.read(out+".json"))["rows"]
  raise unless after.select { _1["type"] }==active.reject { _1["target"]==anchor["target"] }
  raise unless after.find { _1["target"]==anchor["target"] }["reasons"].include?("coverage gap")
  puts "missing #{call["method_name"]} edge withdrawn, independent entries preserved"
end
