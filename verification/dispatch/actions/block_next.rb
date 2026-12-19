require_relative "transaction_exit"
module BlockNext
  extend self
  def jumps(n,stack=[],out=[])
    return out unless n
    if [Prism::BlockNode,Prism::LambdaNode,Prism::WhileNode,Prism::UntilNode,Prism::ForNode].include?(n.class)
      stack=stack+[n]
    end
    out << [n,stack.last] if Prism::NextNode===n
    n.compact_child_nodes.each { jumps(_1,stack,out) }
    out
  end

  def split(fn)
    return unless Prism::StatementsNode===fn.body
    tx=fn.body.body.last
    return unless Prism::CallNode===tx && tx.name==:transaction && !tx.receiver && !tx.arguments &&
      Prism::BlockNode===tx.block && Prism::StatementsNode===tx.block.body
    return if fn.breadth_first_search { |n| [Prism::ReturnNode,Prism::BreakNode,Prism::RedoNode,Prism::RescueNode,Prism::EnsureNode].include?(n.class) }
    outer,inner=jumps(tx.block).partition { |_,b| b.equal?(tx.block) }
    return unless outer.size==1
    jump=outer.first.first
    args=jump.arguments&.arguments
    return unless args&.size==1 && AssociationGuard.call(args.first,:save!) && !args.first.arguments
    recv=args.first.receiver
    return unless Prism::LocalVariableReadNode===recv && fn.parameters&.requireds&.first&.name==recv.name
    return if fn.breadth_first_search { |n| n.respond_to?(:name) && n.name==recv.name && !(Prism::LocalVariableReadNode===n || Prism::RequiredParameterNode===n) }
    [tx,tx.block.body.body.last,recv.name.to_s,outer+inner]
  end

  def leaf(law,ty)
    ["leaf",law,ty]
  end

  def expression(type)
    ["transaction",["seq",["choice",["jump",leaf("save!","true")],leaf("continue","nil")],
      ["choice",leaf("normal",type),leaf("absent","nil")]]]
  end

  def derive(root,ledger,table,facts)
    proofs={}
    pending=[]
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      parsed=Prism.parse(src)
      raise path unless parsed.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      parsed.value.statements.body.grep(Prism::ClassNode).each do |cl|
        next unless cl.body && Prism::ConstantReadNode===cl.constant_path
        owner="::"+cl.constant_path.slice
        cl.body.body.grep(Prism::DefNode).each do |fn|
          next if fn.receiver && !(Prism::SelfNode===fn.receiver)
          key=[owner,!!fn.receiver,fn.name.to_s]
          next unless table[key] && !table[key]["result"] && Prism::StatementsNode===fn.body
          t=fn.body.body.last
          next unless Prism::CallNode===t
          row=TransactionExit.lookup(index,t)
          next unless row
          if row["candidates"]==["::FileUtils#rm_f"] && t.arguments&.arguments&.size==1 && !t.block
            prev=fn.body.body[-2]
            arg=t.arguments.arguments.first
            next unless Prism::LocalVariableReadNode===arg && Prism::LocalVariableWriteNode===prev && prev.name==arg.name
            map=prev.value
            next unless Prism::CallNode===map && map.name==:map && Prism::BlockNode===map.block
            match=rows.select { |r| r["site"].last=="map" && r["site"][2].values_at("line","column")==AssociationGuard.span(map).take(2) }
            next unless match.size==1 && match.first["original"]=="::Array[::String]" && match.first["candidates"]==["::Array#map"]
            next unless AssociationGuard.nodes(fn,Prism::ReturnNode).all? { !_1.arguments }
            proofs[key]={key:,type:"::Array[::String]?",deps:["rm_f",key.join("/")],edges:[row,match.first]}
          else
            pending << [key,fn,row]
          end
        end
      end
    end
    pending.each do |key,fn,row|
      next unless fn.body.body.size==1 && !fn.body.body.last.block && AssociationGuard.nodes(fn,Prism::ReturnNode).empty?
      source=proofs.values.find { |p| k=p[:key]; k[1] && row["candidates"]==[k.first+"."+k.last] }
      next unless source
      proofs[key]={key:,type:source[:type],deps:source[:deps]+[key.join("/")],edges:[row]}
    end
    pending.each do |key,fn,row|
      next unless TransactionExit::TARGETS.include?(row["candidates"].first)
      tx,tail,param,steps=split(fn)
      next unless tx
      model=facts["models"].find { "::"+_1["name"]==key.first }
      next unless model
      associations=model["associations"].select { _1["macro"]=="has_many" && !_1["held"] }
      next unless associations.size==1
      a=associations.first
      associated=facts["models"].find { _1["name"]==a["model"] }
      inverse=associated["associations"].select { _1["model"]==model["name"] && _1["macro"]=="belongs_to" && !_1["held"] }
      next unless inverse.size==1
      deps=["transaction","next","save!","entry:"+key.join("/")]
      if Prism::CallNode===tail && !tail.receiver && !tail.block
        parent=proofs[[key.first,false,tail.name.to_s]]
        next unless parent
        deps+=parent[:deps]
        type="::Array[::String]"
      elsif Prism::IfNode===tail && !tail.subsequent && tail.statements&.body&.size==1
        each=tail.statements.body.first
        next unless Prism::CallNode===each && each.name==:each && Prism::BlockNode===each.block && Prism::LocalVariableReadNode===each.receiver
        var=each.receiver.name
        stores=AssociationGuard.nodes(fn,Prism::LocalVariableWriteNode).select { _1.name==var }
        next unless stores.size==1 && tx.block.body.body.include?(stores.first)
        rhs=stores.first.value
        next unless Prism::IfNode===rhs && rhs.subsequent&.statements&.slice=="[]"
        next unless rhs.statements.slice=="#{param}.#{inverse.first["name"]}.#{a["name"]}.excluding(#{param}).order(:id).to_a"
        deps+=["association:"+a["name"],"Array#each","no-element-mutation"]
        type="::Array[::#{a["model"]}]"
      else
        next
      end
      entries=ledger["rows"].select { _1["site"].last==key.last }
      proofs[key]={key:,type:"(true | #{type} | nil)",param:,input:"::"+a["model"],deps:,edges:[row],entries:,
        association:a,inverse:inverse.first,expr:expression(type),jumps:steps.map { |n,b| [AssociationGuard.span(n),AssociationGuard.span(b),b.equal?(tx.block)] }}
    end
    selectors=proofs.values.filter_map { |p| p[:key].last if p[:param] }
    Dir.glob("spec/**/*.rb",base:root).each do |path|
      src=File.read("#{root}/#{path}")
      next unless selectors.any? { src.include?(_1) }
      parsed=Prism.parse(src)
      raise path unless parsed.success?
      AssociationGuard.nodes(parsed.value,Prism::CallNode).each do |c|
        next unless selectors.include?(c.name.to_s)
        proofs.values.each do |p|
          next unless p[:param] && p[:key].last==c.name.to_s
          next if p[:entries].any? { _1["site"].first==path }
          (p[:outside_index]||=[]) << {path:,sha:Digest::SHA256.hexdigest(src),span:AssociationGuard.span(c),
            source:c.slice,hold:"unindexed spec; requires input contract"}
        end
      end
    end
    proofs.values
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=BlockNext.derive(root,ledger,table,JSON.parse(File.read(boot)))
  edits=[]
  plans.each do |p|
    next if p[:param] && ENV["CLOSED_INPUT"]!="1"
    next if ENV["REVOKE"]=="entry:"+p[:key].join("/")
    edits << [p[:key],p[:param],p[:input]] if p[:param] && ENV["PROJECT_INPUT"]=="1" && ENV["HOLD_INPUT"]!=p[:key].join("/")
    next if !p[:param] && ENV["PROJECT_RM"]!="1"
    next if p[:deps].include?("rm_f") && ENV["RM_VALUE"]!="1"
    next if p[:deps].include?(ENV["REVOKE"])
    edits << [p[:key],nil,p[:type]]
  end
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,edits:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["rm_f without noop returns its path array despite RBS void, stable constant and lookup",
      "CLOSED_INPUT: all entries including factory, controller and external callers pass associated model; not inferred from association uniqueness",
      "transaction returns block or rollback nil, save! true; standard relation, Array#each, no hidden element mutation, nonlocal exits or rebinding"]}))
  p edits
end
