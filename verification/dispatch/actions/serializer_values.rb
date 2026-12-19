require_relative "super_keys"

module SerializerValues
  extend self
  def derive(fn,only,edits,edge,ids,models,calls)
    owner=edge["receiver"]
    key=[owner,false,fn.name.to_s]
    plan={key:,edge:,ids:ids.dup,writes:[],columns:[],absent:[],unknown:[]}
    body=fn.body.body.dup
    if Prism::LocalVariableReadNode===only
      init=body.shift
      return plan.merge(unknown:["dynamic list"]) unless Prism::LocalVariableWriteNode===init && init.name==only.name
      only=init.value
    end
    return plan.merge(unknown:["nonliteral list or additional paths"]) unless Prism::ArrayNode===only &&
      only.elements.all? { Prism::SymbolNode===_1 } && body[1...-1]==edits && Prism::LocalVariableWriteNode===body.first
    values=["nil"]
    plan[:ids].concat(["serializer.root_off","serializer.only",owner+".attribute_names"])
    only.elements.each do |arg|
      name=arg.unescaped
      plan[:ids] << owner+"#"+name
      cols=models.fetch(owner).fetch("attributes").select { _1["name"]==name }
      if cols.empty?
        plan[:absent] << name
        next
      end
      col=cols.fetch(0)
      plan[:columns] << col
      type=col["reads"]
      case type
      when "::ActiveSupport::TimeWithZone"
        plan[:ids] << "time.as_json"
        values << "::String"
      when "bool","::Float","::String","::Integer"
        values << type
      else
        plan[:unknown] << name
      end
    end
    edits.each do |edit|
      label,v=edit.arguments.arguments
      e=CachePaths.lookup(calls,v)
      unless e
        plan[:unknown] << label.unescaped
        next
      end
      w={label:label.unescaped,edge:e}
      plan[:writes] << w
      plan[:ids].concat(e["dependencies"])
      if e["hold"].empty? && e["original"]=="::String"
        values << "::String"
        next
      end
      recv=CachePaths.lookup(calls,v.receiver)
      if AssociationGuard.call(v,:try) && v.arguments&.arguments&.size==1 &&
          Prism::SymbolNode===v.arguments.arguments.first && recv && recv["hold"].empty? &&
          e["candidates"].include?("::ActiveSupport::Tryable#try") &&
          (e["candidates"]-["::ActiveSupport::Tryable#try","::NilClass#try"]).empty?
        target=recv["original"].delete_prefix("(").delete_suffix(" | nil)")
        name=v.arguments.arguments.first.unescaped
        attrs=models.dig(target,"attributes")&.select { _1["name"]==name }
        if attrs&.one? && attrs.first["reads"]=="::String"
          plan[:ids].concat(recv["dependencies"]+[target+"#"+name,"try.symbol"])
          w.merge!(receiver:recv,reader:target+"#"+name,attribute:attrs.first)
          values << "::String"
          next
        end
      end
      plan[:unknown] << label.unescaped
    end
    plan[:ids].uniq!
    plan[:to]="::Hash[(::String | ::Symbol), (#{values.uniq.sort.join(' | ')})]" if plan[:unknown].empty?
    plan
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  models=JSON.parse(File.read(boot))["models"].to_h { ["::"+_1["name"],_1] }
  rows=ledger["rows"].group_by { _1["site"].first }
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=[]
  serializer_keys(root,index) do |fn,only,edits,edge,ids|
    calls=rows.fetch(edge["site"].first).group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
    plans << SerializerValues.derive(fn,only,edits,edge,ids,models,calls)
  end
  changes=plans.select { _1[:to] && !_1[:ids].include?(ENV["REVOKE"]) && table.dig(_1[:key],"result")==false }.map { [_1[:key],nil,_1[:to]] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,changes)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
    index:Digest::SHA256.file(index).hexdigest,assumptions:["stable super chain, no custom serialization or alias mutation",
      "root disabled, serializable names subset of schema without selected SQL aliases, standard only intersection",
      "schema reader or nil, standard scalar JSON and time encoding, ordinary try dispatch and Hash"]}))
  p changes,plans.map { _1[:unknown] }
end
