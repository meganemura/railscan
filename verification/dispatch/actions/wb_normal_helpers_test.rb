require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
{"negative"=>[1,3],"assert"=>[0,3],"second"=>[2,1],"config"=>[2,0]}.each do |mode,counts|
  root=out+"-"+mode
  data=JSON.parse(File.read(root+".json"))
  raise unless data["held"]==[mode] && data["edges"].size==9
  session=File.read(root+"/session_test_helper.rbs")
  oauth=File.read(root+"/oauth_test_helper.rbs")
  raise unless [session.scan(/} -> true$/).size,oauth.lines.grep(/def configure_mcp_server:/).first.scan("::String?").size]==counts
end
# Setter return and assignment expression differ.
receiver=Object.new
def receiver.value=(x)
  :ignored
end
raise unless (receiver.value=nil).nil? && receiver.public_send(:value=,nil)==:ignored
