require_relative "association_guard"
module StringPaths
  extend self
  def leaves(n)
    case n
    when Prism::StatementsNode then leaves(n.body.last)
    when Prism::IfNode then leaves(n.statements)+leaves(n.subsequent)
    when Prism::UnlessNode then leaves(n.statements)+leaves(n.else_clause)
    when Prism::ElseNode then leaves(n.statements)
    when Prism::ReturnNode
      args=n.arguments&.arguments
      args&.size==1 ? leaves(args.first) : [nil]
    else [n]
    end
  end

  def proof(fn,index)
    return unless Prism::StatementsNode===fn.body
    returns=AssociationGuard.nodes(fn,Prism::ReturnNode)
    values=(leaves(fn.body)+returns.flat_map { leaves(_1) }).uniq
    return unless values.all? { AssociationGuard.call(_1,:html_safe) && _1.receiver && !_1.arguments }
    edges=values.map do |node|
      rows=index[[*AssociationGuard.span(node),"html_safe"]]
      return unless rows&.size==1
      row=rows.first
      if row["candidates"]==["::String#html_safe"] && row["hold"].empty?
        {edge:row,assumption:"::String#html_safe"}
      elsif row["candidates"].empty? && AssociationGuard.call(node.receiver,:inner_html) && !node.receiver.arguments
        {edge:row,assumption:"inner_html returns String and html_safe uses String contract",receiver:node.receiver.slice}
      else
        return
      end
    end
    edges
  end

  def plans(root,ledger,table)
    defs={}
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      parsed=Prism.parse(src)
      raise path unless parsed.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      parsed.value.statements.body.each do |cl|
        next unless (Prism::ClassNode===cl || Prism::ModuleNode===cl) && cl.body && Prism::ConstantReadNode===cl.constant_path
        cl.body.body.grep(Prism::DefNode).each do |fn|
          next if fn.receiver && !(Prism::SelfNode===fn.receiver)
          key=["::"+cl.constant_path.slice,!!fn.receiver,fn.name.to_s]
          next unless table[key] && !table[key]["result"]
          defs[key]=defs.key?(key) ? nil : [fn,index]
        end
      end
    end
    facts={}
    defs.compact.each do |key,(fn,index)|
      edges=proof(fn,index)
      next unless edges
      ids=["::String#html_safe",key.join("/")]+edges.map { _1[:assumption] }
      active=(!edges.any? { _1[:receiver] } || ENV["STRING_HTML"]=="1") && !ids.include?(ENV["REVOKE"])
      facts[key]={key:,edges:,ids:ids.uniq,active:}
    end
    loop do
      before=facts.size
      defs.compact.each do |key,(fn,index)|
        next if facts.key?(key) || !(Prism::StatementsNode===fn.body)
        next unless AssociationGuard.nodes(fn,Prism::ReturnNode).empty?
        c=fn.body.body.last
        next unless Prism::CallNode===c && !c.safe_navigation? && !c.block && Prism::ConstantReadNode===c.receiver
        parent=["::"+c.receiver.slice,true,c.name.to_s]
        next unless facts[parent]
        rows=index[[*AssociationGuard.span(c),c.name.to_s]]
        next unless rows&.size==1 && rows.first["hold"].empty? && rows.first["candidates"]==[parent.first+"."+parent.last]
        ids=facts[parent][:ids]+[key.join("/")]
        facts[key]={key:,parent:,edge:rows.first,ids:,active:facts[parent][:active] && !ids.include?(ENV["REVOKE"])}
      end
      break if facts.size==before
    end
    facts.values
  end
end
if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"]
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=StringPaths.plans(root,ledger,table)
  edits=plans.select { _1[:active] }.map { [_1[:key],nil,"::String"] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["same indexed source, class definitions, lexical constants, lookup and receiver hierarchy including subclasses",
      "normal html_safe returns String subtype; STRING_HTML requires unresolved inner_html receiver contract",
      "propagation restricted to unique stable constant dispatch; no nonlocal control injection"]}))
  p edits
end
