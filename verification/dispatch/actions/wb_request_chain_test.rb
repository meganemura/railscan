require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
data=JSON.parse(File.read(out+".json"))
raise unless data["edges"].size==17
{"receiver"=>4,"forward"=>2,"callback"=>1,"lookup"=>1,"tests"=>7}.each do |mode,n|
  root=out+"-"+mode
  raise unless JSON.parse(File.read(root+".json"))["held"]==[mode]
  missed=data["rules"].count do |name,old,_,_|
    path=root+"/oauth/authorization_code"+(name.start_with?("self.") ? "" : "/redemption")+".rbs"
    File.readlines(path).any?{|l|l.include?("def #{name}:") && l.include?(old)}
  end
  raise unless missed==n
  other="/oauth/device_grant/redemption.rbs"
  raise unless File.read(root+other)==File.read(base+other)
end
