require "json"
require "digest"
require_relative "wb_endpoint_guard"
base,trial,out=ARGV
def gains(dir,mode,engine)
  delta=JSON.parse(File.read(File.join(dir,"d#{mode}.#{engine}.json")))
  raise unless %w[missing added held drift errors_added errors_removed].all?{|k|delta.fetch(k).empty?}
  rows=delta.fetch("gains")
  raise unless rows.uniq==rows
  rows
end
groups=%w[mixed live fixture].map do |mode|
  by_engine=%w[s r].map do |e|
    prior=gains(base,mode,e)
    current=gains(trial,mode,e)
    raise unless (prior-current).empty?
    diff=current-prior
    raise unless diff.map(&:last).sort==%w[== each empty? last public_addresses resolve_public_ips]
    data=JSON.parse(File.read(File.join(trial,"#{mode}.#{e}.json")))
    file=data.fetch("files").find{|f|f["path"]==EndpointGuard::FILE}
    diff.map do |path,start,finish,name|
      raise unless path==EndpointGuard::FILE
      found=file.fetch("calls").select{|r|r.values_at("start","end","method_name")==[start,finish,name]}
      raise unless found.one? && found.first["kind"]=="typed"
      c=found.first
      type=%w[each ==].include?(name) ? nil : c.fetch("return_type")
      raise if type && type.match?(/\b(untyped|bot|void)\b/)
      [name,start,c.fetch("method_decls"),type]
    end.sort_by(&:first)
  end
  raise unless by_engine.first==by_engine.last
  by_engine.first
end
raise unless groups.uniq.one?
def slots(dir)
  File.readlines(File.join(dir,"count/sigfactory.tsv"),chomp:true).to_h{|line|*k,v=line.split("\t");[k,v]}
end
a,b=[base,trial].map{|dir|slots(dir)}
raise unless a.size==943 && a.keys==b.keys
changes=a.keys.select{|k|a[k]!=b[k]}
raise unless changes==[["::Oauth::ClientMetadataDocument","false","public_addresses","result"]]
raise unless a[changes.first]=="untyped" && b[changes.first]=="::Array[::String]"
require "rbs"
join=JSON.parse(File.read(trial+"/join.json")).fetch("rows")
resolved=%w[s r].map do |engine|
  data=JSON.parse(File.read("#{trial}/mixed.#{engine}.json"))
  gains(trial,"mixed",engine).filter_map do |path,start,finish,name|
    file=data["files"].find{|f|f["path"]==path}
    matches=file.fetch("calls").select{|r|r.values_at("start","end","method_name")==[start,finish,name]}
    raise unless matches.size==1 && matches.first["kind"]=="typed"
    call=matches.first
    next if path==EndpointGuard::FILE && %w[each ==].include?(name)
    split=join.find{|r|path==EndpointGuard::FILE && r["method"]==name && r["mixed"]["start"]==start}
    if split
      raise unless [split["mixed"]["end"],split["mixed"]["full_end"]].include?(finish)
      finish=split["mixed"]["end"]
      type=split.fetch("conditional_return")
      decls=split.fetch("paths").flat_map{|p|p["method_decls"]}.uniq
    else
      type=call.fetch("return_type")
      decls=call.fetch("method_decls")
    end
    raise if decls.empty? || type.match?(/\b(untyped|void|bot)\b/)
    RBS::Parser.parse_type(type,require_eof:true)
    [path,start,finish,name,decls,type]
  end.sort_by(&:to_s)
end
raise unless resolved.first==resolved.last && resolved.first.size==18
File.write(out,JSON.pretty_generate({ledger:Digest::SHA256.file(trial+"/exit.json").hexdigest,
 join:Digest::SHA256.file(trial+"/join.json").hexdigest,changes:changes,rows:groups.first,
 projected:resolved.first,exclude:["each has no normal continuation","equality is a checker logic marker"],
 verified:false,rename:false}))
