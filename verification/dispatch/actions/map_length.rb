require_relative "association_guard"

# Conditional cardinality for a fresh singleton passed through two maps.
def ordinary_map(c)
  return false unless Prism::CallNode===c && c.name==:map && !c.arguments && !c.safe_navigation? && Prism::BlockNode===c.block
  !c.breadth_first_search { |n| Prism::BreakNode===n || Prism::ReturnNode===n || Prism::RedoNode===n }
end

def length_chain(first,outer,inner)
  return unless AssociationGuard.call(first,:first) && !first.arguments
  build=first.receiver
  return unless AssociationGuard.call(build,outer.name) && !build.receiver
  input=build.arguments&.arguments&.first
  return unless Prism::ArrayNode===input && input.elements.one? && Prism::LocalVariableReadNode===input.elements.first
  return unless Prism::StatementsNode===outer.body && Prism::BeginNode===inner.body &&
    !inner.body.rescue_clause && !inner.body.else_clause
  a=outer.body.body.last
  b=inner.body.statements.body.last
  return unless ordinary_map(a) && ordinary_map(b) && AssociationGuard.call(a.receiver,inner.name)
  arg=a.receiver.arguments&.arguments
  return unless arg&.one? && Prism::LocalVariableReadNode===arg.first && arg.first.name==outer.parameters.requireds.first.name
  return unless Prism::LocalVariableReadNode===b.receiver && b.receiver.name==inner.parameters.requireds.first.name
  return if [inner,outer].any? { |f| f.breadth_first_search { |n| Prism::ReturnNode===n || Prism::BreakNode===n } }
  [input,b,a,first].map { AssociationGuard.span(_1) }
end

if __FILE__==$PROGRAM_NAME
  root,index,out=ARGV
  rows=JSON.parse(File.read(index))["rows"]
  trees={}
  lookup=lambda do |path|
    trees[path] ||= begin
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      file=rows.select { _1["site"].first==path }
      raise unless file.any? && file.all? { _1["site"][1]==sha }
      Prism.parse(src).value
    end
  end
  plans=[]
  rows.select { _1["site"].last=="first" && _1["original"].include?("_Unsaved") }.each do |edge|
    path,_,a,b=edge["site"]
    tree=lookup.call(path)
    first=AssociationGuard.nodes(tree,Prism::CallNode).find { _1.name==:first && AssociationGuard.span(_1)==[a,b].flat_map { |x| x.values_at("line","column") } }
    next unless first && Prism::CallNode===first.receiver
    find_def=lambda do |node,source|
      hits=rows.select { |r| p,_,s,e,name=r["site"]; p==source && name==node.name.to_s &&
        [s,e].flat_map { _1.values_at("line","column") }==AssociationGuard.span(node) }
      next unless hits.one? && hits.first["candidates"].one? && hits.first["hold"].empty?
      owner,name=hits.first["candidates"].first.split(".")
      next unless name
      defs=rows.map { _1["site"].first }.uniq.grep(%r{/models/}).flat_map do |file|
        lookup.call(file).statements.body.grep(Prism::ClassNode).select { "::"+_1.constant_path.slice==owner }.flat_map do |cl|
          cl.body.body.grep(Prism::DefNode).filter_map { |fn| [fn,file,hits.first] if Prism::SelfNode===fn.receiver && fn.name.to_s==name }
        end
      end
      defs.first if defs.one?
    end
    outer,file,e1=find_def.call(first.receiver,path)
    next unless outer && Prism::StatementsNode===outer.body && ordinary_map(outer.body.body.last)
    inner,src,e2=find_def.call(outer.body.body.last.receiver,file)
    next unless inner
    spans=length_chain(first,outer,inner)
    next unless spans
    plans << {edge:,e1:,e2:,spans:,files:[path,src,file,path],inner_sha:Digest::SHA256.file("#{root}/#{src}").hexdigest,
      requires:["standard Array#map preserves length on normal exit","stable targets and parameter binding, no input mutation or nonlocal exit including ensure"]}
  end
  File.write(out,JSON.pretty_generate({plans:,verified:false,rename:false}))
  p plans.size
end
