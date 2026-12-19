require_relative "cache_store_paths"
module OwnerExits
  extend self
  DELETE=%w[::ActiveRecord::Relation#delete_all ::ActiveRecord::Batches::BatchEnumerator#delete_all].freeze

  def derive(root,ledger,table,facts)
    plans=[]
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      next unless path.start_with?("app/models/")
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise path unless tree.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
        next unless cl.body && Prism::ConstantReadNode===cl.constant_path
        owner="::"+cl.constant_path.slice
        model=facts["models"].find { "::"+_1["name"]==owner && _1["path"]==path }
        cl.body.body.grep(Prism::DefNode).each do |fn|
          next if fn.receiver && !(Prism::SelfNode===fn.receiver)
          key=[owner,!!fn.receiver,fn.name.to_s]
          next unless table[key] && !table[key]["result"]
          c=CachePaths.tail(fn)
          next unless Prism::CallNode===c && !c.block && !c.arguments && !c.safe_navigation?
          row=CachePaths.lookup(index,c)
          next unless row && row["candidates"].size==1 && row["hold"].empty?
          candidate=row["candidates"].first
          ids=[candidate,"source:"+path]
          if DELETE.include?(candidate)
            plans << {key:,type:"::Integer",row:,ids:}
          elsif model && !fn.receiver && !c.receiver && fn.body.body.size==1 && candidate==owner+"#"+c.name.to_s
            attrs=model["attributes"].select { _1["name"]==c.name.to_s && _1["reads"]=="::String" }
            next unless attrs.size==1
            next if cl.body.body.grep(Prism::DefNode).any? { !_1.receiver && _1.name==c.name }
            plans << {key:,type:"::String?",row:,attribute:attrs.first,ids:ids+["attribute-read","unsaved-or-null"]}
          end
        end
      end
    end
    plans
  end
end
if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=OwnerExits.derive(root,ledger,table,JSON.parse(File.read(boot)))
  edits=[]
  plans.each do |p|
    next if p[:ids].include?(ENV["REVOKE"])
    edits << [p[:key],p[:param],p[:type]]
  end
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,edits:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["standard relation or batch delete_all returns affected count on normal exit",
      "boot attribute read contract extended with nil even for NOT NULL, stable lookup including descendants and no dynamic overrides"]}))
  p edits
end
