require "tmpdir"
require "digest"
require "fileutils"
full,count,out,*dirs=ARGV
facts=JSON.parse(File.read(full+"/facts.json"))
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
models=JSON.parse(File.read(count)).map { |row| o,k,n=row.fetch("key"); ["::"+o,k=="singleton",n] }
raise unless models.size==286
Dir.mkdir(out)
base=full+"/sig/sigfactory"
original=nil
[nil,*dirs].each do |delta|
  if ENV["FULL_TREE"]=="1"
    dir=delta || base
    raise unless Dir.chdir(base){Dir["**/*.rbs"]}.all?{|p|File.file?(File.join(dir,p))}
  end
  run=lambda do |dir|
    unless ENV["FULL_TREE"]=="1"
      FileUtils.cp_r(base+"/.",dir)
      FileUtils.cp_r(delta+"/.",dir) if delta
    end
    table,nested=SigCount.slots(facts,dir)
    summary=Derived.summary(table)
    raise unless summary.values_at("slots","methods")==[943,613]
    raise if !delta && summary["derived"]!=203
    sig=SigCount.methods(dir)
    rows={}
    table.each do |key,info|
      params=info["params"]
      [[["result"],info["result"]],*params.map { |n,t| [["param",n],t] }].each do |slot,typed|
        type=typed ? sig.fetch(key).dig(* (slot.size==1 ? ["result"] : ["params",slot.last])).to_s : "untyped"
        rows[[*key,slot.join(":")]]=type
      end
    end
    raise unless rows.size==943 && (!original || original.keys==rows.keys)
    original ||= rows
    label=delta ? File.basename(delta) : "base"
    gains=rows.select { |k,v| original[k]=="untyped" && v!="untyped" }
    changed=rows.select { |k,v| original[k]!="untyped" && original[k]!=v }
    missing=models.reject { table.key?(_1) }
    data={boot:,summary:,nested:,missing:,gains:gains.to_a,changed:changed.to_a,verified:false,rename:false}
    File.write("#{out}/#{label}.json",JSON.generate(data))
    File.open("#{out}/#{label}.tsv","w") { |f| rows.each { |k,v| f.puts [*k,v].join("\t") } }
    p [label,summary,missing.size,gains.size,changed.size,nested.size]
  end
  ENV["FULL_TREE"]=="1" ? run.call(dir) : Dir.mktmpdir { |tmp| run.call(tmp) }
end
