require_relative "cache_store_paths"

module NestedElements
  extend self

  def filter(fn,index,owner)
    t=CachePaths.tail(fn)
    return unless Prism::CallNode===t && t.name==:filter_map && Prism::BlockNode===t.block && !t.safe_navigation?
    edge=CachePaths.direct(index,t,"::Enumerable#filter_map")
    b=t.block.body
    return unless edge && Prism::BeginNode===b && !b.else_clause && !b.ensure_clause && b.statements&.body&.size==1
    rescue_node=b.rescue_clause
    return unless rescue_node && !rescue_node.subsequent && rescue_node.statements&.body&.size==1 &&
      Prism::NilNode===rescue_node.statements.body.first
    make=b.statements.body.first
    return unless AssociationGuard.call(make,:find_or_create_by!) && !make.receiver
    create=CachePaths.direct(index,make,owner+".find_or_create_by!")
    return unless create && create["original"]==owner
    {from:"::Array[untyped]",to:"::Array[#{owner}]",edges:[edge,create],ids:["filter_map",owner+".find_or_create_by!"]}
  end

  def pairs(fn,index,owner,model)
    t=CachePaths.tail(fn)
    return unless AssociationGuard.call(t,:to_h) && !t.arguments && model
    pluck=t.receiver
    return unless AssociationGuard.call(pluck,:pluck) && !pluck.receiver && pluck.arguments&.arguments&.size==2
    pair=CachePaths.direct(index,pluck,owner+".pluck")
    hash=CachePaths.direct(index,t,"::Array#to_h")
    return unless pair && hash
    columns=pluck.arguments.arguments.map do |arg|
      return unless Prism::SymbolNode===arg
      matches=model["attributes"].select { _1["name"]==arg.unescaped }
      return unless matches.size==1 && matches.first["reads"].match?(/\A::[A-Z]\w*\z/)
      matches.first
    end
    types=columns.map { _1["reads"]+(_1["null"] ? "?" : "") }
    {from:"::Hash[untyped, untyped]",to:"::Hash[#{types.join(', ')}]",columns:,edges:[pair,hash],ids:[owner+".pluck","Array#to_h"]}
  end

  def plans(root,facts,ledger,nested)
    results={}
    models=facts["models"].to_h { ["::"+_1["name"],_1] }
    candidates=nested.select { _1["status"]=="nested" && _1["key"][1] }.to_h { [_1["key"],_1["results"].first.first] }
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      next unless rows.any? { (block_given? ? %w[find_each each_with_object] : %w[pluck filter_map]).include?(_1["site"].last) }
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise path unless tree.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
        next unless cl.body && Prism::ConstantReadNode===cl.constant_path
        owner="::"+cl.constant_path.slice
        fns=cl.body.body.grep(Prism::DefNode).select { Prism::SelfNode===_1.receiver && candidates[[owner,true,_1.name.to_s]] }
        fns.each do |fn|
          key=[owner,true,fn.name.to_s]
          p=block_given? ? yield(fn,index,owner,models[owner]) : filter(fn,index,owner) || pairs(fn,index,owner,models[owner])
          next unless p
          next if block_given? && p[:from]!=nested.find { _1["key"]==key }["results"].first.last.first
          results[key]=p.merge(file:candidates[key],key:)
        end
        next if block_given?
        fns.each do |fn|
          next unless Prism::StatementsNode===fn.body
          c=fn.body.body.last
          next unless Prism::CallNode===c && !c.receiver && !c.block &&
            AssociationGuard.nodes(fn,Prism::ReturnNode).all? { !_1.arguments }
          parent=results[[owner,true,c.name.to_s]]
          edge=CachePaths.direct(index,c,owner+"."+c.name.to_s)
          next unless parent && edge
          key=[owner,true,fn.name.to_s]
          results[key]={key:,file:candidates[key],from:parent[:from]+" | nil",to:parent[:to]+" | nil",
            ids:parent[:ids]+[owner+"."+c.name.to_s],edges:[edge],parent:parent[:key]}
        end
      end
    end
    results.values
  end
end

def NestedElements.project(*args,&rule)
  root,prior,methods,index,boot,nested,out=args
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  plans=NestedElements.plans(root,JSON.parse(File.read(boot)),ledger,JSON.parse(File.read(nested)),&rule)
  plans.reject! { _1[:ids].include?(ENV["REVOKE"]) }
  FileUtils.cp_r(prior,out)
  plans.group_by { _1[:file] }.each do |file,group|
    src=File.read("#{prior}/#{file}")
    raise unless Digest::SHA256.hexdigest(src)==data["signatures"].fetch(file)
    decls=RBS::Parser.parse_signature(src).last
    changes=group.map do |p|
      owner,_,name=p[:key]
      hits=decls.select { _1.name.to_s==owner }.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:singleton && _1.name.to_s==name }
      raise unless hits.size==1 && hits.first.overloads.size==1
      loc=hits.first.overloads.first.method_type.type.return_type.location
      raise [loc.source,p].inspect unless loc.source==p[:from]
      [loc.start_pos,loc.end_pos,p[:to]]
    end
    changes.sort.reverse_each { |a,b,t| src[a...b]=t }
    RBS::Parser.parse_signature(src)
    File.write("#{out}/#{file}",src)
    data["signatures"][file]=Digest::SHA256.hexdigest(src)
  end
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({plans:,verified:false,rename:false,boot:data["boot"],index:Digest::SHA256.file(index).hexdigest,
    assumptions:rule ? plans.flat_map { _1.fetch(:requires) }.uniq : ["stable class dispatch, stored columns obey schema, two-column sync pluck preserves order",
      "standard filter_map drops nil, find_or_create_by! returns instance or raises; no alias mutation or nonlocal exit"]}))
  p plans.map { _1[:key] }
end
NestedElements.project(*ARGV) if __FILE__==$PROGRAM_NAME
