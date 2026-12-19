require_relative "cache_store_paths"

root,prior,methods,index,proof,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
source=JSON.parse(File.read(proof))
raise unless data["boot"]==ledger["boot"] && source["boot"]==data["boot"]
table=data["methods"].to_h { [_1["key"],_1] }
plans=[]
source["plans"].select { _1["paths"] }.group_by { _1["key"].first }.each do |owner,group|
  paths=group.first["paths"]
  key=[owner,false,"initialize"]
  next unless table[key]
  entries=ledger["rows"].select { _1["candidates"].include?(owner+".new") }
  next unless entries.map { _1["site"] }.tally==paths.map { _1["edge"]["site"] }.tally && entries.all? { _1["hold"].empty? }
  types=paths.map do |origin|
    path,sha,a,b=origin["edge"]["site"]
    src=File.read("#{root}/#{path}")
    raise unless Digest::SHA256.hexdigest(src)==sha
    tree=Prism.parse(src)
    raise unless tree.success?
    matches=AssociationGuard.nodes(tree.value,Prism::CallNode).select { _1.name==:new && AssociationGuard.span(_1)==[a,b].flat_map { |p| p.values_at("line","column") } }
    raise unless matches.one?
    arg=matches.first.arguments.arguments.first
    if origin["literal"]
      raise unless arg.slice==origin["literal"] && Prism::HashNode===arg && arg.elements.any? &&
        arg.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key && Prism::IntegerNode===_1.value }
      "::Hash[::Symbol, ::Integer]"
    else
      helper=origin.fetch("helper")
      raise unless AssociationGuard.span(arg)==helper["site"].values_at(2,3).flat_map { _1.values_at("line","column") } &&
        helper["original"]=="::ActionController::Parameters" && origin["api"]["candidates"]==["::ActionController::Parameters#permit"]
      helper["original"]
    end
  end
  defs=ledger["rows"].group_by { _1["site"].first }.filter_map do |path,rows|
    next unless rows.any? { group.first["ids"].include?(_1["site"][1]) }
    src=File.read("#{root}/#{path}")
    raise unless Digest::SHA256.hexdigest(src)==rows.first["site"][1]
    cl=Prism.parse(src).value.statements.body.grep(Prism::ClassNode).find { "::"+_1.constant_path.slice==owner }
    cl&.body&.body&.grep(Prism::DefNode)&.find { !_1.receiver && _1.name==:initialize }
  end
  next unless defs.one?
  name=defs.first.parameters.requireds.first.name.to_s
  next unless table[key]["params"][name]==false && types.uniq.size>1
  plans << {change:[key,name,"("+types.uniq.join(" | ")+")"],entries:,types:,ids:["closed:"+owner,"permit.parameters",*entries.map { _1["site"][1] }]}
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
p changes
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  inputs:[index,proof].map { Digest::SHA256.file(_1).hexdigest },assumptions:["only inventoried constructor entries, ordinary new and permit dispatch"]}))
