require_relative "cache_store_paths"
require_relative "error_guard"
module ErrorGuard
  extend self
  def witness(fn)
    original=implied_guard(fn)
    return unless original
    assign,stop,*rest=fn.body.body
    bind=assign.value.predicate.receiver.body.body.first
    return if fn.breadth_first_search { |n| n.respond_to?(:name) && n.name==bind.name && !n.equal?(bind) &&
      !(Prism::LocalVariableReadNode===n) }
    uses=rest.flat_map { AssociationGuard.nodes(_1,Prism::CallNode) }.select { |c|
      Prism::LocalVariableReadNode===c.receiver && c.receiver.name==bind.name }
    return if uses.empty?
    {original:,name:fn.name,source:AssociationGuard.span(bind.value),selector:bind.value.name.to_s,
      flag:assign.name,guard:AssociationGuard.span(stop),uses:uses.map { |c| [c.name,AssociationGuard.span(c)] }}
  end
end

if __FILE__==$PROGRAM_NAME
  root,ledger,out=ARGV
  rows=JSON.parse(File.read(ledger))["rows"]
  proofs=rows.group_by { _1["site"].first }.flat_map do |path,sites|
    next [] unless path.start_with?("app/controllers/")
    src=File.read("#{root}/#{path}")
    sha=Digest::SHA256.hexdigest(src)
    raise path unless sites.all? { _1["site"][1]==sha }
    tree=Prism.parse(src)
    raise unless tree.success?
    AssociationGuard.nodes(tree.value,Prism::DefNode).filter_map do |fn|
      w=ErrorGuard.witness(fn)
      next unless w
      edges=sites.select { |r| _,_,a,b,n=r["site"]; w[:selector]==n && w[:source]==[a["line"],a["column"],b["line"],b["column"]] }
      next unless edges.size==1 && edges.first["hold"].empty? && edges.first["candidates"].size==1
      w.merge(path:,sha:,edge:edges.first)
    end
  end
  File.write(out,JSON.pretty_generate({proofs:,verified:false,
    assumes:["nil uses ordinary !; error string truthy; no hidden local mutation or control transfer; use reached after guard"]}))
  p proofs.map { _1.values_at(:name,:uses) }
end
