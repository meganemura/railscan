require_relative "error_correlation"

module NullableUse
  extend self
  def safe_guard(fn)
    return [] unless Prism::StatementsNode===fn.body
    body=fn.body.body
    body.each_cons(2).flat_map do |write,guard|
      next [] unless Prism::LocalVariableWriteNode===write && Prism::IfNode===guard && !guard.subsequent
      next [] unless guard.statements&.body&.size==1 && Prism::ReturnNode===guard.statements.body.first
      test=guard.predicate
      next [] unless AssociationGuard.call(test,:blank?) && !test.arguments
      send=test.receiver
      next [] unless Prism::CallNode===send && send.safe_navigation? && !send.block &&
        Prism::LocalVariableReadNode===send.receiver && send.receiver.name==write.name
      next [] if fn.breadth_first_search { |n| n.respond_to?(:name) && n.name==write.name && !n.equal?(write) && !(Prism::LocalVariableReadNode===n) }
      AssociationGuard.nodes(fn,Prism::CallNode).filter_map do |use|
        next unless use.location.start_offset>=guard.location.end_offset && Prism::LocalVariableReadNode===use.receiver &&
          use.receiver.name==write.name
        {rule:"nil-safe send then blank? return",guard:AssociationGuard.span(guard),use:AssociationGuard.span(use),name:use.name.to_s}
      end
    end
  end

  def witnesses(fn)
    proof=ErrorGuard.witness(fn)
    extra=proof ? proof[:uses].map { |name,span| {rule:"truthy error then return",guard:proof[:guard],use:span,name:name.to_s} } : []
    extra+safe_guard(fn)
  end
end

if __FILE__==$PROGRAM_NAME
  root,index,delta,out=ARGV
  ledger=JSON.parse(File.read(index))
  rows=ledger["rows"].group_by { _1["site"].first }
  results=JSON.parse(File.read(delta))["errors_added"].map do |(path,diag),count|
    c=diag["call"]
    item={path:,count:,diag:,witness:nil}
    next item unless c && diag["code"]=="Ruby::NoMethod" && c["receiver_type"].to_s.include?("nil")
    src=File.read("#{root}/#{path}")
    sha=Digest::SHA256.hexdigest(src)
    raise unless rows.fetch(path).all? { _1["site"][1]==sha }
    tree=Prism.parse(src)
    raise path unless tree.success?
    a,b=c.values_at("start","end")
    span=[a["line"],a["column"],b["line"],b["column"]]
    proofs=AssociationGuard.nodes(tree.value,Prism::DefNode).flat_map { NullableUse.witnesses(_1) }
    selected=proofs.select { _1[:name]==c["method_name"] && _1[:use]==span }
    item.merge(sha:,witness:selected.size==1 ? selected.first : nil)
  end
  File.write(out,JSON.pretty_generate({results:,verified:false,suppress:false,assumes:["nil.blank? true, standard !, no hidden local mutations or nonlocal control changes"]}))
  p results.map { _1[:witness]&.fetch(:rule) }.tally
end
