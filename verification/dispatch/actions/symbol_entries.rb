require_relative "cache_store_paths"

root,index,out,boot=ARGV
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(boot).hexdigest
models=JSON.parse(File.read(boot))["models"].to_h { ["::"+_1["name"],_1] }
methods=ledger.fetch("methods").to_h { [_1.fetch("key"),_1] }
implicit=[]
explicit=[]
ledger.fetch("rows").group_by { _1["site"].first }.each do |path,rows|
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise path unless rows.all? { _1["site"][1]==sha }
  tree=Prism.parse(src)
  raise path unless tree.success?
  calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
  AssociationGuard.nodes(tree.value,Prism::CallNode).each do |c|
    host=calls[[*AssociationGuard.span(c),c.name.to_s]]
    edge=host.first if host&.one?
    if c.name==:as_json
      options=c.arguments&.arguments
      explicit << {path:,sha:,span:AssociationGuard.span(c),edge:,receiver:c.receiver&.slice,
        input:options&.map(&:slice),default_options:!options && !c.block,closed:false}
    end
    next unless Prism::BlockArgumentNode===c.block && Prism::SymbolNode===c.block.expression
    sym=c.block.expression
    name=sym.unescaped
    holds=[]
    deps=["Symbol#to_proc","source:"+path,"selector:"+name]
    if edge
      deps.concat(edge["dependencies"])
      holds << "ambiguous host" unless edge["candidates"].one?
      holds << "nonstandard yield or arity" unless %w[map select reject filter filter_map each find group_by index_by any? all? none?].include?(c.name.to_s) &&
        !c.arguments && !c.safe_navigation? && [["::Array#"+c.name.to_s],["::Enumerable#"+c.name.to_s]].include?(edge["candidates"])
      m=edge["receiver"].to_s.match(/\A::Array\[(::[A-Z]\w*(?:::[A-Z]\w*)*)\]\z/)
      unless m
        fresh=edge["receiver"].to_s.match(/\A::Array\[\((::[A-Z]\w*) & \1::_Unsaved\)\]\z/)
        if fresh && models.key?(fresh[1]) && methods.key?([fresh[1],false,name])
          m=fresh
          deps << "unsaved_interface:"+m[1]
        end
      end
      unless m
        relation=edge["receiver"].to_s.match(/\A(::[A-Z]\w*)::ActiveRecord_(?:Relation|Associations_CollectionProxy)\z/)
        if relation && models.key?(relation[1])
          m=relation
          deps << "relation_yield:"+m[1]
        end
      end
      holds << "unknown yielded receiver" unless m
    else
      holds << "host span missing or ambiguous"
    end
    candidate=nil
    attribute=nil
    if holds.empty?
      key=[m[1],false,name]
      if methods.key?(key)
        candidate=key
      elsif (attrs=models.dig(m[1],"attributes")&.select { _1["name"]==name })&.one?
        candidate=key
        attribute=attrs.first
        deps << "generated_reader:"+m[1]+"#"+name
      else
        holds << "lookup not in app table"
      end
    end
    deps.concat(["hierarchy:"+m[1],"visibility:"+m[1]+"#"+name,"body:"+m[1]+"#"+name]) if candidate
    implicit << {path:,sha:,span:AssociationGuard.span(sym),name:,host:c.name,edge:,candidate:,attribute:,holds:,deps:deps.uniq,closed:false}
  end
end
File.write(out,JSON.pretty_generate({implicit:,explicit:,boot:ledger["boot"],index:Digest::SHA256.file(index).hexdigest,
  verified:false,rename:false,assumes:["ordinary Symbol#to_proc, one element per yield where modeled, exact runtime class and public lookup still required"]}))
p [implicit.size,implicit.count { _1[:candidate] },implicit.flat_map { _1[:holds] }.tally,explicit.size]
p implicit.select { _1[:name]=="as_json" }.map { _1.values_at(:path,:span,:holds) }
