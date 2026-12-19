require "json"
require "rbconfig"
root,full,index,coverage,base,out,id=ARGV
raise if File.exist?(out) || id.to_s.empty?
# Coverage identifies the pre-write method universe. Only the emitted parent
# manifest, never the stale after-count, is evidence for downstream calls.
stages=[["wb_write_count",base,out+"-writes"],["wb_transaction",out+"-writes",out+"-tx"],["wb_private",out+"-tx",out]]
summary=[]
stages.each do |script,prior,dest|
  args=[root,full,index]
  args << coverage unless script=="wb_private"
  system({"REVOKE"=>id},RbConfig.ruby,File.join(__dir__,script+".rb"),*args,prior,dest,exception:true)
  proof=JSON.parse(File.read(dest+".json"))
  raise unless proof["changes"]==proof["plans"].reject { _1["ids"].include?(id) }
  summary << [script,proof["changes"].size]
end
File.write(out+"-replay.json",JSON.generate({id:,summary:,verified:false,rename:false}))
p summary
