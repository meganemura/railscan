require_relative "mint_replay"
require "open3"
source,root,out=ARGV
pin(source,"1ad1d9515f76ea00d97a00e5f1bc4ad8ec1e84cc428c07505c83a555d2121def")
require File.expand_path(source)
# Only explicit pins from the six ledgers. No claim of global caller coverage.
files=File.read(File.join(__dir__,"saturate.rb")).split("__END__\n").last.lines
sources={}
files.each do |line|
  sha,path=line.split
  JSON.parse(pin("#{root}/#{path}",sha)).fetch("pins").each do |p,v|
    raise if sources.key?(p) && sources[p]!=v
    sources[p]=v
  end
end
boot=Digest::SHA256.file("#{root}/wbfacts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
base=JSON.parse(pin("#{root}/sat2/tests.json","ce1b5b985c062afaaa6ca92b4477db69aee9f960b718123c845d9ed3c390efe7")).first
rules=base.fetch("rules")
raise unless rules.all?{|r|r.fetch("current")}
def snapshot(boot,src,rules)
  entries=rules.map do |r|
    {"key"=>r["head"],"boot"=>boot,"origin"=>{"fields"=>{"dependencies"=>r["needs"].map{|i|{"key"=>i}}}}}
  end
  EvidenceOrder.snapshot({"boot"=>boot,"sources"=>src,"evidence"=>entries})
end
def version(boot,sources)
  {boot:boot,sources:sources.map{|k,v|JSON.generate([k,v])}}
end
old=snapshot(boot,sources,rules)
index=old.to_h{|k,v|[v.fetch(:id),k]}
raise unless index.size==old.size
cases=[]
targets=[]
edits=[sources,sources.to_a.reverse.to_h,sources.merge("added"=>"new"),sources.merge(sources.keys.first=>"changed")]
edits+=sources.keys.map{|drop|sources.reject{|s,_|s==drop}}
edits.each_with_index do |src,i|
  replay=EvidenceOrder.replay(old,snapshot(boot,src,rules))
  current=replay.fetch(:trace).map{|r|index.fetch(r.fetch(:head))}
  raise unless current==(i<2 ? base.fetch("trace") : [])
  cases << [version(boot,src),current]
  targets << [i<2,true]
end
[version("other",sources),version(boot,edits[2]),version(boot,edits[3])].each do |v|
  cases<<[v,base.fetch("trace")]
  targets<<[false,false]
end
Dir.mkdir(out)
file="#{out}/cases.json"
File.write(file,JSON.generate({old:version(boot,sources),rules:rules,snapshots:cases}))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Manifest.lean"),file)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==targets
p [sources.size,rules.size,cases.size,targets.tally]
