require_relative "cache_store_paths"

root,prior,methods,index,proof,contract,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
inputs=JSON.parse(File.read(proof))
raise unless [ledger,inputs].all? { _1["boot"]==data["boot"] }
table=data["methods"].to_h { [_1["key"],_1] }
types=JSON.parse(File.read(contract)).fetch("types")
raise unless types.sort==%w[String Symbol NilClass Numeric TrueClass FalseClass Date Time StringIO IO ActionDispatch::Http::UploadedFile Rack::Test::UploadedFile].sort
scalar="("+(types.reject { %w[TrueClass FalseClass NilClass].include?(_1) }.map { "::"+_1 }+%w[bool nil]).join(" | ")+")"
plans=[]
inputs["plans"].select { _1["inputs"] }.each do |plan|
  owner=plan["key"].first
  paths=plan["inputs"]
  sites=ledger["rows"].select { _1["candidates"].include?(owner+".new") }.map { _1["site"] }
  next unless sites.tally==paths.map { _1["edge"]["site"] }.tally
  next unless sites.all? { |s| Digest::SHA256.file("#{root}/#{s.first}").hexdigest==s[1] }
  source=plan["evidence"].filter_map { _1.dig("edge","site") }.first
  next unless source
  src=File.read("#{root}/#{source.first}")
  raise unless Digest::SHA256.hexdigest(src)==source[1]
  tree=Prism.parse(src)
  raise unless tree.success?
  cl=tree.value.statements.body.grep(Prism::ClassNode).find { "::"+_1.constant_path.slice==owner }
  defs=cl.body.body.grep(Prism::DefNode).reject(&:receiver)
  init=defs.find { _1.name==:initialize }
  slot=init.parameters.requireds.first.name
  readers=cl.body.body.select { AssociationGuard.call(_1,:attr_reader) && !_1.receiver }.flat_map { _1.arguments.arguments.grep(Prism::SymbolNode).map(&:unescaped) }
  inferred={}
  init.body.body.grep(Prism::InstanceVariableWriteNode).each do |w|
    c=w.value
    next unless AssociationGuard.call(c,:[]) && Prism::LocalVariableReadNode===c.receiver && c.receiver.name==slot && c.arguments.arguments.one?
    k=c.arguments.arguments.first
    next unless Prism::SymbolNode===k
    next unless paths.all? { |p|
      if p["literal"]
        hash=Prism.parse(p["literal"]).value.statements.body.first
        Prism::HashNode===hash && hash.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key && _1.key.unescaped!=k.unescaped }
      else
        p["keys"].include?(k.unescaped) && p.dig("api","candidates")==["::ActionController::Parameters#permit"]
      end
    }
    next unless AssociationGuard.nodes(cl,Prism::InstanceVariableWriteNode).count { _1.name==w.name }==1
    name=w.name.to_s.delete_prefix("@")
    next unless readers.include?(name) && table.dig([owner,false,name],"result")==false
    inferred[w.name]=scalar
    plans << {key:[owner,false,name],type:scalar,paths:,selector:k.unescaped,ids:[source[1],"closed:"+owner,"permit.scalars","reader:"+name]}
  end
  next if inferred.empty?
  defs.each do |fn|
    tail=CachePaths.tail(fn)
    next unless Prism::HashNode===tail && table.dig([owner,false,fn.name.to_s],"result")==false
    fields={}
    valid=tail.elements.all? do |a|
      next false unless Prism::AssocNode===a && Prism::SymbolNode===a.key && Prism::InstanceVariableReadNode===a.value
      name=a.value.name.to_s.delete_prefix("@")
      type=inferred[a.value.name]
      if !type && readers.include?(name) && table.dig([owner,false,name],"result")
        hits=data["signatures"].keys.flat_map do |file|
          s=File.read("#{prior}/#{file}")
          next [] unless s.include?("class #{owner}")
          RBS::Parser.parse_signature(s).last.select { |d| d.respond_to?(:members) && d.name.to_s==owner }.flat_map(&:members)
            .grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:instance && _1.name.to_s==name }
        end
        if hits.one? && hits.first.overloads.one?
          result=hits.first.overloads.first.method_type.type.return_type.location.source
          type=result if %w[::Symbol ::Integer].include?(result)
        end
      end
      next false unless type && a.key.unescaped.match?(/\A[a-z]\w*\z/)
      fields[a.key.unescaped]=type
    end
    next unless valid && fields.values.include?(scalar)
    plans << {key:[owner,false,fn.name.to_s],type:"{ "+fields.map { |k,v| "#{k}: #{v}" }.join(", ")+" }",
      fields:,ids:plans.select { _1[:key].first==owner }.flat_map { _1[:ids] }.uniq+["reader_ivar_agreement"]}
  end
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { [_1[:key],nil,_1[:type]] }
p changes.map(&:first)
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
if changes.any?
  name="dispatch_upload_types.rbs"
  raise if File.exist?("#{out}/#{name}")
  decl="module ::Rack::Test\nend\nclass ::Rack::Test::UploadedFile\nend\nclass ::ActionDispatch::Http::UploadedFile\nend\n"
  RBS::Parser.parse_signature(decl)
  File.write("#{out}/#{name}",decl)
  data["signatures"][name]=Digest::SHA256.hexdigest(decl)
end
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  inputs:[index,proof,contract].map { Digest::SHA256.file(_1).hexdigest },assumptions:["same scalar contract and nominal upload classes, stable Parameters key access, absent key returns nil",
    "only listed constructors, standard attr_reader equals initialized ivar, no subsequent writes or overrides"]}))
