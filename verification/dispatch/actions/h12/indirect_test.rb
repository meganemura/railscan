require "json"
require "tmpdir"
file,root=ARGV
Dir.mktmpdir do |dir|
  run=lambda do |data|
    name="#{dir}/routes.json"
    File.write(name,JSON.generate(data))
    raise unless system(RbConfig.ruby,"#{__dir__}/indirect_paths.rb",name,root,"#{dir}/result.json")
    JSON.parse(File.read("#{dir}/result.json"))["rows"].select{|r|r["status"]=="required"}.map{|r|r.values_at("path","scope","pos")}
  end
  data=JSON.parse(File.read(file))
  baseline=run.call(data)
  data["routes"]<<["users","show","/guest",[]]
  guest=run.call(data)
  raise unless (baseline-guest).map{|r|r[1].first}.tally=={"load_showing_user"=>3}
  data["routes"]<<["users","standing","/other",[]]
  other=run.call(data)
  raise unless (guest-other).map{|r|r[1].first}.tally=={"only_user_or_moderator"=>2}
end
