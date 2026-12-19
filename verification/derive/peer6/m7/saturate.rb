require_relative "mint_replay"
require "open3"
root,out=ARGV
base=pin("#{root}/doc/all.tsv","637350205f4ba550677255316d96054cb30af20b51e446ed59f79965664ea8b8").lines
final=pin("#{root}/forms/all.tsv","3ac63283126dac538fd2fcd92cb77817c61af056f750ccdc3d93c2fd60c7e5c1").lines
turbo=ARGV[2]=="turbo"
final=pin("#{root}/turbo/all.tsv","912572c32e74766e8b577e7b8665fb4b3bbcd67bb2e633007c8418df8de4fa74").lines if turbo
by={}
premises={}
DATA.each_line do |l|
  sha,file=l.split
  next if file=="turbo/ledger.json" && !turbo
  ledger=JSON.parse(pin("#{root}/#{file}",sha))
  ledger.fetch("rules").each do |slot,(type,deps)|
    id=Integer(slot)
    raise if by.key?(id) || final[id-1].chomp.split("\t").last!=type
    by[id]=deps.map{|x|Integer===x ? x : premises["#{file.split("/").first}:#{x}"] ||= 1000+premises.size}
  end
end
seed=(2..944).reject{|i|base[i-1].include?("untyped") || by.key?(i)}
raise unless by.size==(turbo ? 84 : 80) && seed.size==530
def rule(i,needs=[],current=true)
  {head:i,needs:needs,current:current}
end
def run(rules)
  found={}
  loop do
    count=found.size
    rules.each{|r|found[r[:head]]=true if r[:current] && r[:needs].all?{|j|found[j]}}
    break if count==found.size
  end
  {rules:rules,trace:found.keys}
end
active=by.map{|i,deps|rule(i,deps)}+seed.map{|i|rule(i)}
tests=[]
Dir.mkdir(out)
cuts=[nil,"timer:coerce","forms:views","container2:json","manual:closed"]
cuts << "turbo:stream" if turbo
cuts.each do |cut|
  raise if cut && !premises.key?(cut)
  sample=run(active+premises.map{|k,i|rule(i,[],k!=cut)})
  tests<<sample
  ids=sample[:trace].select{|i|i<1000}
  raise if !cut && ids.sort!=(2..944).to_a.reject{|i|final[i-1].include?("untyped")}
  p [cut,ids.size,by.keys.size-(by.keys-ids).size]
end
# Synthetic cycle crossing a library boundary. The alternate seed is independent.
loop_rules=[rule(1,[2]),rule(2,[1]),rule(3,[2])]
tests<<run(loop_rules)<<run(loop_rules+[rule(1)])<<run(loop_rules+[rule(1,[],false),rule(2)])
positive=tests.size
tests<<{rules:loop_rules,trace:[1,2,3]}
tests<<tests.first.merge(trace:tests.first[:trace].drop(1))
tests<<tests.first.merge(trace:tests.first[:trace].reverse)
tests<<tests[1].merge(trace:tests.first[:trace])
path="#{out}/tests.json"
File.write(path,JSON.generate(tests))
File.write("#{out}/premises.json",JSON.pretty_generate(premises))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Saturation.lean"),path)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*positive+[false]*4
__END__
94d6e326a39e6375062cabd60a3ab00e9a43056b114d2970719429aad591bc15  container2/ledger.json
6354fce41f32bd6ec30266c74b78b604c30cabff2dbbb40335b71c65d489864c  session2/evidence.json
8d08905109fb4cb7af7dca2143860425cd37f00d0245962d5c9f2323e6a89028  manual/ledger.json
5f5b6979a2840c255b80c052ac370c8cdee6668a963eb4a9980b5c0d2b9b622e  timer/ledger.json
8b3481bbf3cd8dfd22af3f52ee24fe32faf4942b4d69aa2536a436a295d22b54  forms/ledger.json
ce2045ed1571953127850a32e8211c4f0871f1fa4723da373bdcf823b8166870  turbo/ledger.json
