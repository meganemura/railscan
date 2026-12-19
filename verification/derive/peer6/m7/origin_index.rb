require "json"
require "digest"
require "prism"
module OriginIndex
  def self.index(node,owner="",side=false,h={})
    case node
    when Prism::ClassNode, Prism::ModuleNode
      path=node.constant_path.slice
      owner=path.start_with?("::") ? path : "#{owner}::#{path}"
      side=false
    when Prism::CallNode
      if node.name==:class_methods && !node.receiver && !node.arguments && node.block.is_a?(Prism::BlockNode)
        return h unless !side && %w[::Book::Accessable ::Leaf::Searchable ::Leafable ::Oauth::Scoped].include?(owner)
        return index(node.block,owner+"::ClassMethods",false,h)
      end
    when Prism::SingletonClassNode
      return h unless node.expression.is_a?(Prism::SelfNode) && !side
      side=true
    when Prism::DefNode
      return h if node.receiver && (!node.receiver.is_a?(Prism::SelfNode) || side)
      loc=node.location
      span=[loc.start_line,loc.start_offset,loc.end_offset]
      raise if h.key?(span)
      h[span]=[owner,(side || !node.receiver.nil?).to_s,node.name.to_s,node]
      return h
    end
    node.each_child_node{|child|index(child,owner,side,h)}
    h
  end

  def self.check(app,prior,rows)
    cache={}
    prior.zip(rows).filter_map do |r,t|
      next unless r["status"]=="fill" && r["after"]==t["type"] && r["proposal"]==r["after"]
      (owner,label,name),path,digest,span,offset=JSON.parse(r.fetch("id"))
      key=JSON.parse(r["key"])
      raise unless t["key"]==key && owner==key.first && name==key[2]
      table=cache[[path,digest]] ||= begin
        raw=File.binread(File.join(app,path))
        raise path unless Digest::SHA256.hexdigest(raw)==digest
        ast=Prism.parse(raw.force_encoding("UTF-8"))
        raise path unless ast.success?
        index(ast.value)
      end
      hit=table[span]
      params=hit&.last&.parameters&.compact_child_nodes&.map{|n|n.respond_to?(:name) ? n.name.to_s : "?"} || []
      slots=params+["return"]
      [t["line"],key,label,hit&.take(3),offset,slots]
    end
  end
end

module OriginIndex
  def self.attach(app,base_tsv,root,rows,rules,seeds,out)
    prior=pinned(File.join(File.dirname(base_tsv),"fill.json"),"d234b677f7650ce4950dceaa3e6ababe83fea83cb19ef9ca48779446822636c8")
    inventory=verified("#{root}/attr/five/all.tsv","37a436cd64d45d9246090eecae9831bca9f186ad2e6522f30cf563bdbd7516b7").lines(chomp:true)
    origins=check(app,prior,rows)
    expected=[]
    actual=[]
    facts={}
    seen={}
    raise unless origins.size==171
    origins.each do |id,key,label,hit,offset,slots|
      row=rows.fetch(id-2)
      old=prior.fetch(id-2)
      _,path,hash,span,_=JSON.parse(old.fetch("id"))
      raise unless label=="instance" && hit && slots.uniq.size==slots.size && offset>=0
      expected<<{key:JSON.generate(key),value:row.fetch("type")}
      actual<<{key:JSON.generate(hit+[slots.fetch(offset)]),value:old.fetch("proposal")}
      status=if rules.key?(id)
        "later"
      elsif inventory.fetch(id-1).split("\t")!=key+[row["type"]]
        "intermediate_mismatch"
      else
        # This records conditional provenance only. Source correspondence
        # cannot establish the semantic premises of an earlier inference.
        needs=[["source",path,hash],["assumed_rule",old.fetch("rule")]]
        needs<<["concern","class_methods",hit.first] if hit.first.end_with?("::ClassMethods")
        refs=needs.map do |entry|
          ref=600000+(seen[entry] ||= seen.size+1)
          seeds[ref]=entry
          ref
        end
        rules[id]={head:id,needs:refs,current:true,type:row["type"],stage:"conditional_origin",
          hash:hash,span:span,offset:offset,source_id:old.fetch("id")}
        "linked"
      end
      facts[id]={key:key,source:old.fetch("id"),status:status}
    end
    raise unless expected==actual
    Dir.mkdir(out)
    path="#{out}/source.json"
    File.write(path,JSON.generate([expected,actual]))
    log,ok=Open3.capture2e("lean","--run","#{__dir__}/SlotAudit.lean",path)
    raise log unless ok.success? && !log.include?("sorryAx") &&
      JSON.parse(log.lines.last)==[171,[true,false,false,false,false,false]]
    File.write("#{out}/origins.json",JSON.pretty_generate(facts))
    p facts.values.map{|f|f[:status]}.tally
  end
end
