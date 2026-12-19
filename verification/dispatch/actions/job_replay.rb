require "json"
require "rbconfig"
require "digest"
root,base,index,facts,out,id=ARGV
raise if !id || File.exist?(out)
meta=JSON.parse(File.read(base+"-methods.json"))
raise unless meta["boot"]==Digest::SHA256.file(facts).hexdigest
raise unless JSON.parse(File.read(index))["boot"]==meta["boot"]
# Replay both stages from an immutable pre-job base; never reuse downstream RBS.
stages=[["job_self.rb",base,out+"-self"],["job_rest.rb",out+"-self",out]]
changes=[]
removed=[]
stages.each do |script,prior,dest|
  args=[root,prior,index,dest]
  args << facts if script=="job_rest.rb"
  system({"REVOKE"=>id},RbConfig.ruby,File.join(__dir__,script),*args,exception:true)
  proof=JSON.parse(File.read(dest+".json"))
  active,off=proof["plans"].partition { !_1["ids"].include?(id) }
  raise unless active.map { _1["change"] }==proof["changes"]
  changes.concat(proof["changes"])
  removed.concat(off.map { _1["change"] })
end
raise "unknown dependency" if removed.empty?
File.write(out+"-replay.json",JSON.pretty_generate({id:,changes:,removed:,base:,boot:meta["boot"],verified:false}))
p [id,changes.size,removed.size]
