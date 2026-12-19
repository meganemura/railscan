require_relative "exits"
require "fileutils"

# Validate all direct writes to a relation against the same element model.
# An iteration that does not run leaves the previous invariant intact.
class QueryExits < Exits
  def initialize(root,facts,c,node)
    super()
    @root,@c,@node=root,c,node
    @hashes=facts.dig("inputs","files")
    @models=facts["models"].to_h { [_1["name"],_1] }
  end

  def all(tree,klass)
    found=[]
    tree.breadth_first_search { |n| found << n if klass === n; false }
    found.sort_by { _1.location.start_offset }
  end

  def method_at(name)
    loc=@c["defined"][name]
    return unless loc && @hashes[loc["path"]]
    src=File.binread("#{@root}/#{loc["path"]}")
    raise unless Digest::SHA256.hexdigest(src)==@hashes.fetch(loc["path"])
    @trace << [:definition,name,loc,@hashes[loc["path"]]]
    all(Prism.parse(src).value,Prism::DefNode).find { _1.location.start_line==loc["line"] && _1.name.to_s==name }
  end

  def peel(node)
    calls=[]
    while Prism::CallNode === node && node.receiver && !node.safe_navigation? && !node.block
      calls.unshift(node)
      node=node.receiver
    end
    [node,calls]
  end

  def association(parent,name)
    info=@models[parent]&.fetch("associations")&.find { _1["name"]==name.to_s }
    return unless info && info["collection"] && !info["held"] && !info["scoped"] && info["extensions"].empty?
    @trace << [:association,parent,info]
    info["model"]
  end

  def indexed(n)
    return unless n.name==:index_by && n.block&.slice=="&:id" && !n.arguments
    helper=n.receiver
    return unless Prism::CallNode === helper && !helper.receiver && !helper.arguments
    code=method_at(helper.name.to_s)
    return unless code && code.body.body.one?
    memo=code.body.body.first
    return unless Prism::InstanceVariableOrWriteNode === memo
    test=memo.value
    return unless Prism::IfNode === test && Prism::ElseNode === test.subsequent
    return unless test.statements.body.one? && test.subsequent.statements.body.one?
    left,right=test.statements.body.first,test.subsequent.statements.body.first
    return unless Prism::CallNode === left && left.receiver&.slice==test.predicate.slice && !left.arguments
    return unless Prism::CallNode === right && right.name==:where && Prism::ConstantReadNode === right.receiver
    model=right.receiver.slice
    auth=@c["callbacks"].filter_map do |cb|
      next if cb["conditional"] || cb["only"] || cb["except"].any? || !cb["method"]
      fn=method_at(cb["method"])
      next unless fn
      all(fn,Prism::InstanceVariableWriteNode).filter_map do |w|
        next unless w.name==left.receiver.name && Prism::LocalVariableReadNode === w.value
        seed=all(fn,Prism::LocalVariableWriteNode).find { _1.name==w.value.name && _1.location.start_offset<w.location.start_offset }
        next unless seed && Prism::CallNode === seed.value && seed.value.name==:find_by && Prism::ConstantReadNode === seed.value.receiver
        association(seed.value.receiver.slice,left.name)
      end
    end.flatten
    return unless auth.uniq==[model]
    m=@models.fetch(model)
    id=m["attributes"].find { _1["name"]=="id" }
    return unless m["primary_key"]=="id" && id && !id["null"] && id["reads"]=="::Integer"
    @trace << [:index_by,memo.slice,id]
    value(n,"::Hash[::Integer?, ::#{model}]",["collection index_by with built records"])
  end

  def relation(n)
    return unless n.name==:limit && !@node.breadth_first_search { |x| Prism::ReturnNode === x }
    start,steps=peel(n)
    return unless Prism::InstanceVariableReadNode === start && steps.map(&:name)==[:offset,:order,:limit]
    writes=all(@node,Prism::InstanceVariableWriteNode).select { _1.name==start.name }
    return unless writes.size>1 && writes.last.value.location.start_offset==n.location.start_offset &&
      @node.body.body.include?(writes.first)
    model,head=peel(writes.first.value)
    return unless Prism::ConstantReadNode === model && @models[model.slice] && head.map(&:name)==[:all,:eager_load,:preload]
    writes.drop(1).each do |w|
      rhs=w.value
      arms=if Prism::CaseNode === rhs
        return unless rhs.else_clause
        (rhs.conditions+[rhs.else_clause]).map { _1.statements.body.last }
      else [rhs] end
      arms.each do |arm|
        var,chain=peel(arm)
        return unless Prism::InstanceVariableReadNode === var && var.name==start.name
        chain.each_with_index do |op,i|
          next if op.name==:where && !op.arguments && chain[i+1]&.name==:not
          return unless [:where,:not,:joins,:order,:limit,:offset].include?(op.name) && op.arguments
        end
      end
    end
    @trace << [:invariant,model.slice,writes.map { _1.location.start_offset }]
    value(n,"::ActiveRecord::Relation",["model-preserving relation writes"])
  end

  def column(n)
    return unless !n.arguments && !n.block && !n.safe_navigation?
    var=n.receiver
    kind=case var
    when Prism::InstanceVariableReadNode then Prism::InstanceVariableWriteNode
    when Prism::LocalVariableReadNode then Prism::LocalVariableWriteNode
    else return
    end
    writes=all(@node,kind).select { _1.name==var.name }
    return unless writes.one? && writes.first.location.end_offset<n.location.start_offset
    base,calls=peel(writes.first.value)
    return unless calls.size==3 && calls.drop(1).map(&:name)==[:where,:first] && calls[1].arguments && !calls.last.arguments
    if Prism::ConstantReadNode === base
      model=base.slice
      return unless @models[model] && @models[model]["scopes"].include?(calls.first.name.to_s)
    elsif Prism::InstanceVariableReadNode === base
      models=@c["callbacks"].filter_map do |cb|
        next if cb["conditional"] || !cb["only"]&.include?(@node.name.to_s) || cb["except"].include?(@node.name.to_s)
        fn=method_at(cb["method"])
        next unless fn
        w=all(fn,Prism::InstanceVariableWriteNode).find { _1.name==base.name }
        next unless w && Prism::CallNode === w.value && !w.value.receiver
        finder=method_at(w.value.name.to_s)
        next unless finder
        first=finder.body.body.first
        next unless Prism::LocalVariableWriteNode === first && finder.body.body.last.slice==first.name.to_s
        owner,lookup=peel(first.value)
        next unless Prism::ConstantReadNode === owner && lookup.last&.name==:find_by
        association(owner.slice,calls.first.name)
      end
      return unless models.one?
      model=models.first
    else return
    end
    attr=@models.fetch(model)["attributes"].find { _1["name"]==n.name.to_s }
    return unless attr && attr["reads"]=="::String"
    @trace << [:column,model,attr,writes.first.slice]
    values=value(n,"::String",["column reader"])
    values+=value(n,"nil",["nullable"]) if attr["null"]
    values
  end

  def visit(n)
    if Prism::CallNode === n && n.receiver && !n.safe_navigation?
      answer=indexed(n) || relation(n) || column(n)
      return answer if answer
    end
    super
  end
end

if __FILE__==$PROGRAM_NAME
root,prefix,saved,prior,dest=ARGV
raise if File.exist?(dest)
FileUtils.cp_r(prior,dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
controllers=facts["controllers"].to_h { [_1["name"],_1] }
added=JSON.parse(File.read(prefix+".json")).filter_map do |r|
  next unless r["old"]=="untyped" && r["match"] && r["hosts"]==[r["owner"]]
  path="#{dest}/#{r["file"]}"
  src=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r["file"]}")
  pattern=/^(  def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
  next unless src.scan(pattern).one?
  code=File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(code)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  node=Prism.parse(code).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset==r["byte"] }
  plan=QueryExits.new(root,facts,controllers.fetch(r["owner"]),node).result(node)
  next unless plan[:type] && plan[:trace].any? { [:invariant,:index_by,:column].include?(_1.first) }
  type=plan[:type].include?(" | ") ? "(#{plan[:type]})" : plan[:type]
  src.sub!(pattern) { "#{$1}#{type}" }
  RBS::Parser.parse_signature(src)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,src)
  r.slice("owner","name","path","sha","byte").merge(plan:,type:)
end
p added.map { [_1["owner"],_1[:type]] }
File.write(dest+".json",JSON.pretty_generate({added:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["direct writes cover state, ordinary lookup and callback guards, fresh memo or same typed collection",
    "standard scopes and associations, integer or absent ids including built members, nonnil finder roots from indexed model",
    "no hidden rebindings or changed readers, no alternate action entries"]}))
end
