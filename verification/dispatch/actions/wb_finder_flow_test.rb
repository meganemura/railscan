require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
read=->(root){JSON.parse(File.read(root+".json"))}
all=read.call(out)
raise unless all["edges"].size==48 && all["edited"].size==6
access=all["edited"].select{|owner,name|owner=="Oauth::AccessToken" && name.start_with?("find")}
api=[["ApiToken","find_by_raw_token"]]
{"relation"=>access,"header"=>access+api,"tests/ApiToken"=>api,"proxies"=>[]}.each do |mode,removed|
  root=out+"-"+mode.tr("/","_")
  data=read.call(root)
  raise unless data["held"]==[mode] && data["edited"]==all["edited"]-removed
  files=Dir.glob(root+"/{api_token,oauth/access_token,oauth/refresh_token}.rbs")
  src=files.map{|file|File.read(file)}.join
  data["edited"].each do |owner,name|
    key="%a{forwards_to: ::#{owner}.#{name}} def #{name}: (::request_value raw_"
    raise unless src.scan(key).size==(mode=="proxies" ? 0 : 2)
  end
  raise unless src.scan(/def self\.\w+!?: \(::request_value raw_/).size==6-removed.size
end
