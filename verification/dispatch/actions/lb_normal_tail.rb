require "prism"
module NormalTail
  def self.expect_object?(node)
    args=node.arguments&.arguments
    return false unless args&.one? && Prism::KeywordHashNode===args.first
    pairs=args.first.elements
    return false unless pairs.one? && Prism::AssocNode===pairs.first
    key,fields=pairs.first.key,pairs.first.value
    Prism::SymbolNode===key && Prism::ArrayNode===fields &&
      !fields.elements.empty? && fields.elements.all?{|x|Prism::SymbolNode===x}
  end

  def self.prove(body,calls,hold,owner)
    n=body.body.last
    return unless Prism::CallNode===n && !n.safe_navigation?
    return if body.breadth_first_search{|x|Prism::ReturnNode===x || Prism::BreakNode===x || Prism::DefNode===x}
    loc=n.location
    stop=n.block ? n.closing_loc : loc
    return unless stop
    hits=calls.select{|c|c["method_name"]==n.name.to_s &&
      c["start"].values_at("line","column")==[loc.start_line,loc.start_column] &&
      c["end"].values_at("line","column")==[stop.end_line,stop.end_column]}
    return unless hits.one? && hits.first["kind"]=="typed"
    c=hits.first
    ds=c["method_decls"]
    return unless ds&.one?
    target=ds.first
    block=Prism::BlockNode===n.block
    contract,type=case target
    when "::ActionController::Parameters#expect"
      return unless !n.block && expect_object?(n)
      ["expect_single_object","::ActionController::Parameters"]
    when "::ActiveJob.perform_all_later"
      return if n.block
      ["bulk_enqueue_nil","nil"]
    when owner+"::_View#content_tag"
      return unless block && !n.receiver
      ["standard_view_content_tag","::String"]
    else
      return unless c["return_type"]=="nil" && !n.attribute_write?
      ["checker_nil_return","nil"]
    end
    return unless ([target,contract] & hold).empty?
    c.slice("start","end","method_decls","receiver_type").merge("contract"=>contract,"type"=>type,"block"=>block)
  end
end
