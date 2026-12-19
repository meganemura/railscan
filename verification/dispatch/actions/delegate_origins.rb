require_relative "cache_store_paths"

module Origins
  extend self
  def leaves(n)
    case n
    when Prism::IfNode
      leaves(n.statements)+(n.subsequent ? leaves(n.subsequent) : [nil])
    when Prism::ElseNode then leaves(n.statements)
    when Prism::StatementsNode then leaves(n.body.last)
    else [n]
    end
  end

  def callback(controller,cl,path,edge,index,models)
    loc=edge["site"]
    return unless loc.last && !loc.last.end_with?("?")
    c=AssociationGuard.nodes(cl,Prism::CallNode).find { CachePaths.lookup(index,_1)==edge }
    return unless c && !c.arguments && Prism::InstanceVariableReadNode===c.receiver
    action=path["action"]
    options=controller["callbacks"].filter_map do |cb|
      next if cb["conditional"] || !cb["method"] || cb["except"].include?(action) || (cb["only"] && !cb["only"].include?(action))
      defs=cl.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name.to_s==cb["method"] }
      next unless defs.one?
      writes=defs.first.body.body.grep(Prism::InstanceVariableWriteNode).select { _1.name==c.receiver.name }
      next unless writes.one?
      origins=leaves(writes.first.value).compact.map { CachePaths.lookup(index,_1) }
      next unless origins.any? && origins.all? { _1 && _1["candidates"].one? && _1["candidates"].first.match?(/\A::\w+\.(?:new|find_by)\z/) }
      owners=origins.map { _1["candidates"].first.split(".").first }.uniq
      next unless owners.one?
      a=models.dig(owners.first,"associations")&.select { _1["name"]==loc.last }
      next unless a&.one? && a.first["collection"] && !a.first["held"] && !a.first["scoped"] && a.first["extensions"].empty?
      {callback:cb,origins:,association:a.first,kind:"association relation",requires:"nil branch halts or raises, no overriding write, ordinary association scope"}
    end
    options.first if options.one?
  end
end

root,index,boot,flow,union,out=ARGV
facts=JSON.parse(File.read(boot))
ledger=JSON.parse(File.read(index))
delegates=JSON.parse(File.read(flow))
query=JSON.parse(File.read(union))
raise unless [ledger,delegates,query].all? { _1["boot"]==Digest::SHA256.file(boot).hexdigest }
raise unless delegates["inputs"].first==Digest::SHA256.file(index).hexdigest
models=facts["models"].to_h { ["::"+_1["name"],_1] }
paths=delegates["plans"].flat_map { _1["paths"] }.uniq
paths.each do |path|
  next if path["kind"]
  file,sha=path["site"]
  src=File.read("#{root}/#{file}")
  raise unless Digest::SHA256.hexdigest(src)==sha
  rows=ledger["rows"].select { _1["site"].first==file }
  index_by=rows.group_by { |r| _,_,s,t,name=r["site"]; [s["line"],s["column"],t["line"],t["column"],name] }
  path.fetch("edges",[]).reverse_each do |edge|
    candidates=query["plans"].select do |p|
      name,cls,method=p["key"]
      !cls && edge["candidates"]==[name+"#"+method] && p["types"].all? { _1.match?(/\A(?: ::Array\[::\w+\]|::\w+::ActiveRecord_Relation)\z/x) }
    end
    if candidates.one?
      path["evidence"]={kind:"Array or Relation",conditional_only:true,proof:candidates.first,
        requires:"all query parents and memo contracts; union not installed as global RBS"}
      break
    end
    next unless path["edges"].take_while { _1!=edge }.all? { %w[where joins order includes].include?(_1["site"].last) }
    tree=Prism.parse(src)
    next unless tree.success?
    cl=tree.value.statements.body.grep(Prism::ClassNode).first
    next unless cl
    ctl=facts["controllers"].find { _1["name"]=="::"+cl.constant_path.slice }
    next unless ctl
    found=Origins.callback(ctl,cl,path,edge,index_by,models)
    if found
      path["evidence"]=found
      break
    end
  end
end
File.write(out,JSON.pretty_generate({paths:,inputs:[index,flow,union].map { Digest::SHA256.file(_1).hexdigest },
  boot:ledger["boot"],closed:false,rename:false,holds:["external construction","callback effects","unknown grouped state","query branch correlation"]}))
p paths.map { _1["kind"] || _1.dig("evidence",:kind) || _1["unknown"] }.tally
