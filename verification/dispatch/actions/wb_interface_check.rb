require "json"
require "digest"
dir,app,out=ARGV
sites=JSON.parse(File.read(dir+"/sites.json"))
raise unless sites.size==24
def snapshot(path)
  source=JSON.parse(File.read(path))["files"].find{|f|f["path"]=="sample.rb"}
  raise unless source.fetch("diagnostics").empty?
  calls=source.fetch("calls")
  raise unless calls.size==24
  calls.to_h{|r|[r["start"]["line"].to_s,r.values_at("kind","receiver_type","method_decls","return_type")]}
end
before=snapshot(dir+"/probe.json")
raise unless before==snapshot(dir+"/steep.json")
actual=JSON.parse(File.read(app)).fetch("files")
rows=sites.map do |line,(owner,name,mode,type)|
  receiver=mode=="fresh" ? "(#{owner} & #{owner}::_Unsaved)" : owner
  ret=type=="::String?" ? "(::String | nil)" : type
  decl=["#{owner}::_Record##{name}"]
  raise line unless before.fetch(line)==["typed",receiver,decl,ret]
  uses=actual.flat_map do |f|
    (f["calls"]||[]).filter_map do |r|
      next unless r["method_decls"]==decl && r["method_name"]==name
      raise unless r.values_at("kind","return_type")==["typed",ret]
      [f["path"],r["start"],r["end"]]
    end
  end
  {line:,owner:,name:,mode:,decl:,ret:,uses:}
end
raise unless rows.flat_map{|r|r[:uses]}.uniq.size==20
%w[override steep-override].each do |report|
  f=JSON.parse(File.read(dir+"/"+report+".json"))["files"].find{|r|r["path"]=="sample.rb"}
  calls=f.fetch("calls")
  changed=sites.keys.select do |line|
    matches=calls.select{|r|r["start"]["line"].to_s==line}
    raise if matches.size>1
    matches.empty? || matches.first.values_at("kind","receiver_type","method_decls","return_type")!=before.fetch(line)
  end
  raise unless changed.sort==sites.keys.select{|line|sites[line].first=="::Leaf"}.sort
  puts [report,"sample.rb",changed.size,f.fetch("diagnostics").size].inspect
end
# A per-file count cannot establish that the signature loader was clean.
require "rbconfig"
require "tmpdir"
Dir.mktmpdir do |tmp|
  [["probe","override",6,0,1],["steep","steep-override",0,6,6]].each do |base,trial,drift,missing,errors|
    path=tmp+"/delta.json"
    raise unless system(RbConfig.ruby,File.join(__dir__,"span_delta.rb"),dir+"/"+base+".json",dir+"/"+trial+".json",path)
    delta=JSON.parse(File.read(path))
    raise unless delta.fetch("drift").size==drift && delta.fetch("missing").size==missing
    added=delta.fetch("errors_added")
    raise unless added.sum(&:last)==errors
    if trial=="override"
      raise unless added.first.first.first=="shadow/override.rbs" &&
        added.first.first.last["code"]=="RBS::DuplicatedMethodDefinition"
    end
    puts [trial,"all reported files",errors].inspect
  end
end
File.write(out,JSON.pretty_generate({rows:,app:Digest::SHA256.file(app).hexdigest,
  verified:false,rename:false,scope:"checker resolution only; no receiver or entry completeness claim"}))
