require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
read=->(path){JSON.parse(File.read(path+".json"))}
all=read.call(out)
raise unless all["edges"].size==23 && all["edited"].size==7
{"stable"=>%w[format_code],"guard"=>%w[normalize_code],"concern"=>%w[judge_poll! judge_approval_code! approval_code_matches? normalize_code]}.each do |mode,lost|
  path=out+"-"+mode
  raise unless read.call(path)["edited"]==all["edited"]-lost
  src=File.read(path+"/oauth/device_grant.rbs")
  raise unless src.include?("def self.format_code: (::String code)")== (mode!="stable")
end
# Two reads need not agree even with a String? return contract.
values=["a",nil]
seen=[]
seen<<values.shift if values.shift
raise unless seen==[nil]
