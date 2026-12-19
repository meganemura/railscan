require "json"
require "digest"
require "fileutils"
require "rbs"
input,report,out=ARGV
raise if File.exist?(out)
files=JSON.parse(File.read(report))["files"]
sha=->(p){Digest::SHA256.file(p).hexdigest}
one=->(arr){raise unless arr.one?;arr.first}
ledger=[]
reader=["request",["::ActionController::Metal#request"],"::ActionDispatch::Request"]
plans=[
 ["authentication/token_lookup",27,"49126ec788f436f6dc1939bab2d4787e0eb0f5ed8d691296c018ba08e837d250","bearer_token","::String?",
  [reader,["authorization",["::ActionDispatch::Request#authorization"],"(::String | nil)"],
   ["to_s",["::NilClass#to_s","::String#to_s"],'(::String | "")'],["[]",["::String#[]"],"(::String | nil)"]],
  %w[standard_header_values normal_string_conversion regexp_capture]],
 ["authentication",98,"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755","read_request?","bool",
  [reader,reader,*%w[get? head?].map{|m|[m,["::Rack::Request::Helpers#"+m],"bool"]}],
  %w[method_string standard_equality get? head?]]
]
plans.each do |stem,line,digest,name,type,expected,deps|
  path="app/controllers/concerns/"+stem+".rb"
  raise unless sha["tmp/check1764/"+path]==digest
  file=one[files.select{|f|f["path"]==path}]
  raise unless file["status"]=="typed" && file["unchecked"]==[]
  rows=file["calls"].select{|c|c["start"]["line"]==line}
  raise unless rows.all?{|c|c["kind"]=="typed"} && rows.map{|c|c.values_at("method_name","method_decls","return_type")}.tally==expected.tally
  deps+=%w[request_reader stable_dispatch]
  lost=deps & ENV["HOLD"].to_s.split(",")
  sig=stem+".rbs"
  s=File.read(input+"/"+sig)
  raise unless s.sub!(/(def #{Regexp.escape(name)}: .* -> )untyped$/){$1+(lost.empty? ? type : "untyped")}
  RBS::Parser.parse_signature(s)
  FileUtils.mkdir_p(File.dirname(out+"/"+sig))
  File.write(out+"/"+sig,s)
  ledger<<{path:,digest:,name:,type:,deps:,lost:,rows:}
end
File.write(out+".json",JSON.generate({ledger:,report:sha[report],verified:false,rename:false}))
p ledger.select{|x|x[:lost].empty?}.map{|x|x[:name]}
