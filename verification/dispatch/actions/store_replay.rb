require "json"
require "rbconfig"
root,base,facts,out=ARGV
raise if File.exist?(out)
# Start before the two predicates and both dependent notification arguments.
# A changed class epoch withdraws all store generation evidence, including
# subsequent predicate guards; asset results are independent under stable helpers.
base_data=JSON.parse(File.read(base+"-methods.json"))
raise if File.read(base+"/user.rbs").include?("GeneratedAttributeMethods")
expected={"deliver_message_notifications"=>"message","deliver_mod_mail_message_notifications"=>"recipient"}
expected.each { |name,arg| raise unless base_data["methods"].find { _1["key"].last==name }.fetch("params").fetch(arg)==false }
system({"REVOKE"=>"store generation"},RbConfig.ruby,File.join(__dir__,"store_assets.rb"),root,base,facts,out+"-assets",exception:true)
system(RbConfig.ruby,File.join(__dir__,"store_guard.rb"),root,out+"-assets",out,exception:true)
raise unless JSON.parse(File.read(out+"-assets.json"))["active"].empty?
raise unless JSON.parse(File.read(out+".json"))["changes"].empty?
