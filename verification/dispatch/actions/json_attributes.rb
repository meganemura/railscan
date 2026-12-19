require_relative "cache_store_paths"

module JsonAttributes
  extend self
  NAME="::dispatch_json_value"
  DECL="type #{NAME} = nil | bool | ::Integer | ::Float | ::String | ::Array[#{NAME}] | ::Hash[::String, #{NAME}]\n"
  def derive(fn,model,index)
    c=CachePaths.tail(fn)
    return unless AssociationGuard.call(c,:except) && AssociationGuard.call(c.receiver,:attributes) &&
      !c.receiver.receiver && !c.receiver.arguments && c.arguments&.arguments&.all? { Prism::StringNode===_1 }
    read=CachePaths.direct(index,c.receiver,"::ActiveRecord::AttributeMethods#attributes")
    remove=CachePaths.lookup(index,c)
    return unless read && remove && (remove["candidates"]-["::Hash#except"]).empty?
    omit=c.arguments.arguments.map(&:unescaped)
    columns=model["attributes"].reject { omit.include?(_1["name"]) }
    types=columns.map do |a|
      next NAME if a["type"]=="ActiveRecord::Type::Json"
      return unless %w[bool ::Integer ::String ::Float ::ActiveSupport::TimeWithZone].include?(a["reads"])
      a["reads"]
    end
    return unless types.include?(NAME)
    other=types.uniq-[NAME,"bool","::Integer","::String","::Float"]
    type="::Hash[::String, (#{[NAME,*other].join(' | ')})]"
    ids=read["dependencies"]+["Hash#except","columns:"+model["name"],"json.decode","json.mutable_cast","json.no_foreign_mutation"]
    {key:["::"+model["name"],false,fn.name.to_s],edges:[read,remove],columns:,omit:,ids:,type:,
      paths:{persisted:"deserialize JSON text or nil",assigned:"cast through serialize then deserialize",aliased:"requires recursive JSON invariant"}}
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  facts=JSON.parse(File.read(boot))
  rows=ledger["rows"].group_by { _1["site"].first }
  plans=[]
  facts["models"].each do |model|
    path=model["path"]
    next unless rows[path]&.any? { _1["site"].last=="except" }
    src=File.read("#{root}/#{path}")
    sha=Digest::SHA256.hexdigest(src)
    raise unless facts.dig("inputs","files",path)==sha && rows[path].all? { _1["site"][1]==sha }
    calls=rows[path].group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
    tree=Prism.parse(src)
    raise unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
      next unless cl.constant_path.slice==model["name"]
      cl.body.body.grep(Prism::DefNode).each do |fn|
        next if fn.receiver
        p=JsonAttributes.derive(fn,model,calls)
        plans << p if p && table.dig(p[:key],"result")==false
      end
    end
  end
  changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { [_1[:key],nil,_1[:type]] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,changes)
  if changes.any?
    path="dispatch_json_value.rbs"
    raise if File.exist?("#{out}/#{path}")
    RBS::Parser.parse_signature(JsonAttributes::DECL)
    File.write("#{out}/#{path}",JsonAttributes::DECL)
    data["signatures"][path]=Digest::SHA256.hexdigest(JsonAttributes::DECL)
  end
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
    index:Digest::SHA256.file(index).hexdigest,assumptions:["stable attributes and Hash#except, only schema columns or nil; no virtual or selected aliases",
      "JSON text decoded with string keys, date parsing off, no custom codecs or foreign in-place changes"]}))
  p changes
end
