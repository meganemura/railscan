require_relative "cache_store_paths"

root,prior,methods,index,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==data["boot"]
table=data.fetch("methods").to_h { [_1["key"],_1] }
plans=[]
ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
  src=File.read("#{root}/#{path}")
  next unless src.match?(/^\s*self\s*$/)
  sha=Digest::SHA256.hexdigest(src)
  raise path unless rows.all? { _1["site"][1]==sha }
  tree=Prism.parse(src)
  raise path unless tree.success?
  calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
  tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
    next unless Prism::StatementsNode===cl.body && Prism::ConstantReadNode===cl.constant_path
    owner="::"+cl.constant_path.slice
    defs=cl.body.body.grep(Prism::DefNode)
    defs.each do |fn|
      next if fn.receiver || !(Prism::SelfNode===CachePaths.tail(fn))
      key=[owner,false,fn.name.to_s]
      next unless table.dig(key,"result")==false
      ids=[sha,owner+"#"+fn.name.to_s]
      plans << {key:,ids:,to:"self",path:,span:AssociationGuard.span(fn)}
      defs.each do |f|
        next unless Prism::SelfNode===f.receiver
        dest=[owner,true,f.name.to_s]
        next unless table.dig(dest,"result")==false
        c=CachePaths.tail(f)
        next unless Prism::CallNode===c && c.name==:map && !c.safe_navigation? && !c.arguments &&
          Prism::BlockNode===c.block && Prism::StatementsNode===c.block.body && c.block.body.body.size==1
        next unless AssociationGuard.nodes(c,Prism::NextNode).empty?
        step=c.block.body.body.first
        next unless AssociationGuard.call(step,fn.name) && AssociationGuard.call(step.receiver,:new) && !step.receiver.receiver
        ctor=CachePaths.lookup(calls,step.receiver)
        call=CachePaths.direct(calls,step,ids.last)
        map=CachePaths.lookup(calls,c)
        source=CachePaths.lookup(calls,c.receiver)
        next unless call && ctor && ctor["candidates"]==[owner+".new"] && map && source && source["candidates"].one?
        next unless ctor["original"]=="(#{owner} & #{owner}::_Unsaved)"
        next unless map["candidates"].empty? || map["candidates"]==["::Array#map"]
        plans << {key:dest,ids:ids+["Array#map",owner+".new",*source["candidates"]],to:"::Array[#{ctor["original"]}]",
          edges:[source,map,ctor,call],requires:"source returns ordinary Array, single model constructor, stable same-receiver dispatch"}
      end
    end
  end
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { [_1[:key],nil,_1[:to]] }
p changes
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  index:Digest::SHA256.file(index).hexdigest,assumptions:["normal exit with unchanged self, no overriding nonlocal control or dispatch"]}))
