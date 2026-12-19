require "prism"
require "rbs"
require "json"
require "digest"
require "fileutils"
require_relative "slot_patch"

module AssociationGuard
  module_function
  def nodes(tree,kind)
    list=[]
    tree.breadth_first_search { |n| list << n if kind===n; false }
    list
  end

  def call(n,name)
    Prism::CallNode===n && n.name==name && !n.safe_navigation? && !n.block
  end

  def shape(fn,owner)
    return unless Prism::SelfNode===fn.receiver && Prism::StatementsNode===fn.body && fn.body.body.size==3
    w,g,t=fn.body.body
    return unless Prism::LocalVariableWriteNode===w && call(w.value,:last) && !w.value.arguments
    rel=w.value.receiver
    return unless Prism::CallNode===rel && call(rel,rel.name) && !rel.arguments && call(rel.receiver,:[])
    base=rel.receiver.receiver
    return unless Prism::LocalVariableReadNode===base && fn.parameters&.requireds&.first&.name==base.name
    k=rel.receiver.arguments&.arguments
    return unless k&.size==1 && Prism::SymbolNode===k.first
    return unless Prism::IfNode===g && !g.subsequent && g.statements&.body&.size==1
    left=g.predicate
    left=left.left while Prism::AndNode===left
    ret=g.statements.body.first
    return unless Prism::ReturnNode===ret && ret.arguments&.arguments&.size==1
    return unless [left,ret.arguments.arguments.first].all? { Prism::LocalVariableReadNode===_1 && _1.name==w.name }
    return unless nodes(g,Prism::ReturnNode).size==1 && nodes(g,Prism::BlockNode).empty?
    return if g.breadth_first_search { |n| n.respond_to?(:name) && n.name==w.name && !(Prism::LocalVariableReadNode===n) }
    return unless call(t,:create!) && Prism::ConstantReadNode===t.receiver && "::"+t.receiver.slice==owner &&
      t.arguments&.arguments&.size==1 && Prism::LocalVariableReadNode===t.arguments.arguments.first &&
      t.arguments.arguments.first.name==base.name
    [rel.name.to_s,k.first.unescaped,t]
  end

  def span(c)
    l=c.location
    [l.start_line,l.start_column,l.end_line,l.end_column]
  end

  def exits(caller)
    returns=nodes(caller.body,Prism::ReturnNode)
    return unless returns.all? { !_1.arguments } && nodes(caller.body,Prism::BlockNode).all? { |b| nodes(b,Prism::ReturnNode).empty? }
    returns.map { span(_1) }
  end

  def analyze(root,prior,data,ledger)
    deps=[]
    sig={}
    data.fetch("signatures").each do |path,hash|
      src=File.read("#{prior}/#{path}")
      raise path unless Digest::SHA256.hexdigest(src)==hash
      next unless src.include?("ActiveRecord_Associations_CollectionProxy")
      RBS::Parser.parse_signature(src).last.grep(RBS::AST::Declarations::Class).each do |decl|
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
          next unless m.kind==:instance
          ret=m.overloads.map(&:method_type).select { _1.location.source.start_with?("() -> ") }
          next unless ret.size==1
          k=[decl.name.to_s,m.name.to_s]
          sig[k]=sig.key?(k) ? nil : ret.first.type.return_type.location.source
        end
      end
    end
    rows=ledger.fetch("rows")
    edits={}
    rows.group_by { _1["site"].first }.each do |path,local|
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless local.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise unless tree.success?
      local_index=local.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      lookup=lambda do |c,target|
        matches=local_index[[*span(c),c.name.to_s]]
        next unless matches&.size==1 && matches.first["hold"].empty? && matches.first["candidates"]==[target]
        matches.first
      end
      tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
        next unless Prism::ConstantReadNode===cl.constant_path && cl.body
        owner="::"+cl.constant_path.slice
        defs=cl.body.body.grep(Prism::DefNode).select { Prism::SelfNode===_1.receiver }
        defs.each do |fn|
          rel,key,t=shape(fn,owner)
          next unless rel && lookup.call(t,owner+".create!")&.fetch("original")==owner
          proxy=owner+"::ActiveRecord_Associations_CollectionProxy"
          receivers=sig.select { |(_,name),ty| name==rel && ty==proxy }.keys.map(&:first).compact
          next unless receivers.size==1 && sig[[proxy,"last"]]==owner+"?"
          target=owner+"."+fn.name.to_s
          edges=rows.select { _1["site"].last==fn.name.to_s }
          sites=nodes(tree.value,Prism::CallNode).select { _1.name==fn.name }
          next unless sites.any? && edges.size==sites.size && sites.all? { |c|
            args=c.arguments&.arguments
            h=args&.first
            !c.receiver && !c.block && lookup.call(c,target) && args&.size==1 && Prism::KeywordHashNode===h &&
              h.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key } &&
              h.elements.count { _1.key.unescaped==key }==1
          }
          ids=["entry:"+target,"receiver:#{key}=#{receivers.first}","lookup:"+target,"association:"+rel,"last:"+proxy,"create!:"+owner]
          inputs=sites.map do |callsite|
            v=callsite.arguments.arguments.first.elements.find { _1.key.unescaped==key }.value
            matches=Prism::CallNode===v ? local_index.fetch([*span(v),v.name.to_s],[]) : []
            holds=matches.size==1 ? matches.first["hold"].dup : ["no unique direct send"]
            holds << "value contract unresolved" unless matches.size==1 && matches.first["original"]==receivers.first
            {site:span(callsite),value:v.slice,span:span(v),assumed_receiver:receivers.first,
             evidence:matches,hold:holds,verified:false}
          end
          callers=[]
          deps << {inputs:,callers:,path:,sha:,target:,ids:,receiver_choices:receivers,edges:,create:lookup.call(t,owner+".create!")}
          ids.concat(inputs.map { |i| "input:#{path}:#{i[:span].join(':')}" })
          next if ids.include?(ENV["REVOKE"]) || ENV["CLOSED_ASSOC"]!="1"
          edits[[owner,true,fn.name.to_s]]=owner
          defs.each do |caller|
            next unless Prism::StatementsNode===caller.body && sites.include?(caller.body.body.last)
            returns=exits(caller)
            next unless returns
            id="caller:"+owner+"."+caller.name.to_s
            callers << {id:,tail:span(caller.body.body.last),nil_returns:returns,depends:ids}
            next if ENV["REVOKE"]==id
            edits[[owner,true,caller.name.to_s]]=owner+(returns.empty? ? "" : "?")
          end
        end
      end
    end
    [edits,deps]
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"]
  table=data["methods"].to_h { [_1["key"],_1] }
  edits,deps=AssociationGuard.analyze(root,prior,data,ledger)
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits.map { |key,t| [key,nil,t] })
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],deps:,edits:edits.to_a,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["all entries indexed, same receiver lookup including subclasses, standard hash and no hidden local mutation",
      "key value on successful association send is the stated receiver, no other successful dispatch",
      "standard collection.last and single-record create!, invalidate on changes to boot, source, entries, lookup or contracts"]}))
  p edits
end
