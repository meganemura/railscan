require "json"
require "tmpdir"
require "rbconfig"
root,proof=ARGV
Dir.mktmpdir do |dir|
  out=dir+"/result"
  {"order"=>"same_ordered_request","media"=>"media_preserved","both"=>"same_ordered_request,media_preserved",
   "lookup"=>"stable_nested_lookup","sets"=>"same_registered_formats","guard"=>"mismatch_raises",
   "all"=>""}.each do |name,lost|
    system({"HOLD"=>lost},RbConfig.ruby,__dir__+"/wb_format_context.rb",root,proof,out,exception:true)
    row=JSON.parse(File.read(out))["proofs"].first
    expect={"order"=>["response"],"sets"=>["response"],"guard"=>["request"],"media"=>["request"],
            "both"=>[],"lookup"=>[],"all"=>%w[request response]}.fetch(name)
    raise unless row["live"]==expect
    raise unless row["result"]==(expect.empty? ? "::Integer | ::String | true" : "::Integer | ::String")
  end
end
