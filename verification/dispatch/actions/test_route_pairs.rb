require "tmpdir"
require "json"
require "rbconfig"
Dir.mktmpdir do |dir|
  {"000"=>"merge","011"=>"host/Pages","100"=>"host/Pages::Edits",
   "110"=>"stable/pages/edits_controller/id","111"=>""}.each do |expected,key|
    path=dir+"/"+expected
    raise unless system({"HOLD"=>key},RbConfig.ruby,__dir__+"/wb_route_pairs.rb",*ARGV,path)
    rows=JSON.parse(File.read(path)).fetch("rows")
    raise unless rows.map { |r| r["entries"].size }==[16,1,1]
    raise key unless rows.map { |r| r["result"] ? 1 : 0 }.join==expected
  end
end
