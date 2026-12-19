require_relative "cache_store_paths"
root,prior,index,out=ARGV
raise if File.exist?(out)
data,source,ledger=[prior+"-methods.json",prior+".json",index].map { JSON.parse(File.read(_1)) }
raise unless [data,source,ledger].map { _1.fetch("boot") }.uniq.size==1
table=data["methods"].to_h { [_1["key"],_1] }
rows=ledger["rows"].group_by { _1["site"].last }
plans=[]
holds=[]
source["plans"].each do |seed|
  key,param,type=seed["change"]
  next unless param && source["changes"].include?(seed["change"])
  owner=key.first
  path=seed.fetch("path")
  src=File.read("#{root}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==seed["sha"]
  cl=Prism.parse(src).value.statements.body.first
  defs=cl.body.body.grep(Prism::DefNode).reject(&:receiver)
  raise unless defs.map(&:name).uniq.size==defs.size
  perform=defs.find { _1.name==:perform }
  each=perform.body.body.first
  block=each.block.parameters.parameters.requireds
  next unless block.size==1
  known={[:perform,block.first.name]=>seed["ids"]+["Array#each"]}
  edges={}
  defs.each do |target|
    next if target==perform
    name=target.name.to_s
    dest=[owner,false,name]
    sites=rows.fetch(name,[])
    next if sites.empty?
    target.parameters.requireds.each_with_index do |formal,i|
      next unless table.dig(dest,"params",formal.name.to_s)==false
      incoming=sites.map do |r|
        file,sha,start,stop=r["site"]
        next unless file==path && sha==seed["sha"] && r["candidates"]==[owner+"#"+name] && r["receiver"]==owner
        defs.filter_map do |fn|
          call=AssociationGuard.nodes(fn,Prism::CallNode).find do |n|
            l=n.location
            n.name==target.name && !n.receiver && [l.start_line,l.start_column,l.end_line,l.end_column]==start.values_at("line","column")+stop.values_at("line","column")
          end
          next unless call && call.arguments && call.arguments.arguments.size==target.parameters.requireds.size
          arg=call.arguments.arguments[i]
          next unless Prism::LocalVariableReadNode===arg
          next unless arg.depth==AssociationGuard.nodes(fn,Prism::BlockNode).count { |b| b.location.start_offset<arg.location.start_offset && b.location.end_offset>arg.location.end_offset }-(fn==perform ? 1 : 0)
          next if AssociationGuard.nodes(fn,Prism::LocalVariableWriteNode).any? { _1.name==arg.name }
          [fn.name,arg.name,r["site"]]
        end.then { _1.first if _1.size==1 }
      end
      edges[[target.name,formal.name]]=[dest,incoming]
    end
  end
  loop do
    before=known.size
    edges.each do |slot,(dest,incoming)|
      next if known.key?(slot) || !incoming.all? || !incoming.all? { known.key?(_1.first(2)) }
      ids=incoming.flat_map { known.fetch(_1.first(2)) }.uniq+[owner+"#"+dest.last+":entries"]
      known[slot]=ids
      plans << {change:[dest,slot.last.to_s,type],incoming:,ids:}
    end
    break if known.size==before
  end
  holds << [owner,edges.keys-known.keys]
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,holds:,changes:,boot:data["boot"],verified:false,rename:false,
  dependencies:[index,prior+".json"].map { Digest::SHA256.file(_1).hexdigest },
  assumptions:source["assumptions"]+["all helper entries indexed, no external sends, aliases, dynamic selectors, rebinding or block self changes; stable dispatch"]}))
p changes,holds
