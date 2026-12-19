require_relative "cache_store_paths"

root,prior,methods,index,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
raise unless data["boot"]==ledger["boot"]
table=data.fetch("methods").to_h { [_1["key"],_1] }
plans=[]
ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise path unless rows.all? { _1["site"][1]==sha }
  tree=Prism.parse(src)
  raise path unless tree.success?
  calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
  tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
    next unless Prism::StatementsNode===cl.body && Prism::ConstantReadNode===cl.constant_path
    owner="::"+cl.constant_path.slice
    cl.body.body.grep(Prism::DefNode).each do |fn|
      next if fn.receiver
      key=[owner,false,fn.name.to_s]
      next unless table[key] && !table[key]["result"]
      c=CachePaths.tail(fn)
      next unless Prism::CallNode===c && !c.block && !c.safe_navigation?
      writer=nil
      if c.attribute_write?
        next unless Prism::SelfNode===c.receiver && c.arguments.arguments.size==1
        writer=CachePaths.lookup(calls,c)
        next unless writer && writer["candidates"]==[owner+"#"+c.name.to_s]
        c=c.arguments.arguments.first
      end
      next unless Prism::CallNode===c && !c.receiver && !c.block && !c.attribute_write?
      next if c.name.to_s.end_with?("=")
      dep=[owner,false,c.name.to_s]
      edge=CachePaths.direct(calls,c,owner+"#"+c.name.to_s)
      next unless table.dig(dep,"result") && edge && edge["original"].match?(/\A[():A-Za-z0-9_ |?]+\z/) && !edge["original"].include?("untyped")
      plans << {key:,dep:,edge:,writer:,to:edge["original"],ids:[owner+"#"+c.name.to_s,sha]}
    end
  end
end
plans.reject! { _1[:ids].include?(ENV["REVOKE"]) }
p plans.map { [_1[:key],_1[:to]] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,plans.map { [_1[:key],nil,_1[:to]] })
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,verified:false,rename:false,
  inputs:[methods,index].map { Digest::SHA256.file(_1).hexdigest },
  assumptions:["stable same-owner target and prior return derivation, no subclass overrides or nonlocal control",
    "normal assignment expression yields RHS independent of setter result"]}))
