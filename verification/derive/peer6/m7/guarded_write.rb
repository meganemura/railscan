require "fileutils"
require "json"
require "open3"
require "rbs"
out=ARGV.fetch(0)
FileUtils.mkdir_p(out)
mutations={"nil"=>"skip","flag = !flag"=>"flip","flag = true"=>{set:{b:true}},
           "flag = false"=>{set:{b:false}},"flag = other"=>"forget"}
actions={"nil"=>"skip","@saved = 1"=>{writeCell:{op:{store:{key:"@saved",a:"number"}}}},
         "change(x)"=>{writeCell:{op:"opaque"}},"raise"=>"abort"}
def test(yes,no) = {test:{yes:yes,no:no}}
def seq(p,q) = {seq:{p:p,q:q}}
defs=[]
inputs=[]
actions.keys.repeated_permutation(4).each do |left,right,yes,no|
  mutations.each do |src,mutation|
    a=test(actions[left],actions[right])
    b=test(actions[yes],actions[no])
    inputs << seq(a,seq(mutation,b)) << seq(a,seq("forget",b))
    defs << "def run#{defs.size}(flag,other,x); @saved=[1].each { break 's' }; if flag; #{left}; else; #{right}; end; #{src}; if flag; #{yes}; else; #{no}; end; @saved; end"
  end
end
file="#{out}/input.json"
File.write(file,JSON.generate(inputs))
log,status=Open3.capture2e("lean","--run","#{__dir__}/GuardedWrite.lean",file)
raise log unless status.success?
values=JSON.parse(log.lines.last)
raise unless values.size==inputs.size
host=Class.new { def change(x); @saved=x; end }
File.write("#{out}/probe.rb",defs.join("\n"))
host.class_eval(defs.join("\n"))
sig={}
counts=Hash.new(0)
values.each_slice(2).with_index do |(precise,loose),i|
  actual=[true,false].product([true,false],[1,nil,"s",false]).filter_map do |args|
    begin
      r=host.new.public_send("run#{i}",*args)
      r.nil? ? "nil" : "::#{r.class}"
    rescue RuntimeError
      next
    end
  end.uniq
  if precise
    raise unless precise.sort==actual.sort
    sig["run#{i}"]=precise.join(" | ")
    counts[:typed]+=1
    counts[:new]+=1 unless loose
    counts[:narrow]+=1 if loose && loose.size>precise.size
  else
    raise unless actual.empty? || actual.size==4
    if loose
      raise unless actual.empty?
      counts[:unreachable]+=1
    end
    counts[actual.empty? ? :abort : :unknown]+=1
  end
  counts[:baseline]+=1 if loose
end
path="#{out}/probe.rbs"
File.write(path,"class Probe\n"+sig.map { |k,v| "  def #{k}: (bool, bool, ::Integer | ::String | nil | false) -> (#{v})\n" }.join+"end\n")
members=RBS::Parser.parse_signature(File.read(path)).last.fetch(0).members
raise unless members.to_h { |m| [m.name.to_s,m.overloads.first.method_type.type.return_type.to_s] }==sig
raise unless counts=={typed:459,baseline:425,narrow:36,unknown:540,new:100,unreachable:66,abort:281}
ledger=values.each_slice(2).with_index.map do |(precise,loose),i|
  status=if precise
           !loose ? "new" : precise.size<loose.size ? "narrower" : "same"
         else
           loose ? "unreachable" : "held"
         end
  [i,defs.fetch(i),loose,precise,status]
end
File.write("#{out}/changes.json",JSON.generate(ledger))
p counts
