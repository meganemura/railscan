# frozen_string_literal: true
require_relative "map_receiver_chain"

# An argument fact is indexed by the enclosing execution context.
# A missing incoming edge never closes a public parameter.
module BatchHashArgument
  module_function
  def bind(site,source,rows,call)
    owner = source[:key].first
    dest = rows[[owner,:instance,call.name]] or return
    params = dest[:fn].parameters
    return unless params && params.requireds.one? && params.compact_child_nodes == params.requireds &&
      Prism::RequiredParameterNode === params.requireds.first
    {context:site,source:NormalTailGraph.site(source,call),target:dest.except(:fn),
      formal:params.requireds.first.name,verified:false,requires:"exact model dispatch and stable hash contents"}
  end

  def stable?(fn,name)
    !fn.breadth_first_search do |n|
      next false unless n.respond_to?(:name) && n.name == name
      n.type.to_s.start_with?("local_variable_") && !n.is_a?(Prism::LocalVariableReadNode)
    end
  end

  def forward(site,rows)
    row = rows.fetch(site[:chain][:key])
    op = row[:fn].body.body.last.block.body.body.first
    return unless op.arguments&.arguments&.one?
    arg = op.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.depth == 1 && stable?(row[:fn],arg.name)
    proof = site[:arguments][arg.name] or return
    edge = bind(site[:site],row,rows,op) or return
    edge.merge(origin:proof,chain:site[:chain],types:proof[:types])
  end

  def batches(row,rows,models,seeds)
    owner,kind,_ = row[:key]
    fn = row[:fn]
    return [] unless models.include?(owner) && kind == :singleton && Prism::StatementsNode === fn.body
    fn.body.body.grep(Prism::CallNode).filter_map do |outer|
      next unless outer.name == :in_batches && !outer.receiver && Prism::BlockNode === outer.block
      first = outer.block.body
      next unless Prism::StatementsNode === first
      stmt = first.body.first
      each = Prism::LocalVariableWriteNode === stmt ? stmt.value : stmt
      next unless Prism::CallNode === each && each.name == :each && !each.arguments && Prism::BlockNode === each.block
      op = each.block.body
      next unless Prism::StatementsNode === op && op.body.one?
      call = op.body.first
      next unless Prism::CallNode === call && !call.block && !call.safe_navigation? && call.arguments&.arguments&.one?
      next unless [[outer,each.receiver],[each,call.receiver]].all? do |iter,var|
        params = iter.block.parameters
        next false unless Prism::BlockParametersNode === params && params.parameters&.compact_child_nodes&.one?
        param = params.parameters.requireds.first
        Prism::RequiredParameterNode === param && Prism::LocalVariableReadNode === var &&
          var.depth.zero? && var.name == param.name
      end
      arg = call.arguments.arguments.first
      next unless Prism::LocalVariableReadNode === arg && arg.depth == 2
      write = ReuseSources.single_write(fn,arg.name) or next
      next unless write.location.end_offset < outer.location.start_offset
      fetch = write.value
      next unless Prism::CallNode === fetch && Prism::ConstantReadNode === fetch.receiver &&
        !fetch.arguments && !fetch.block && !fetch.safe_navigation?
      proof = seeds[[fetch.receiver.name.to_s,:singleton,fetch.name]] or next
      edge = bind(NormalTailGraph.site(row,outer),row,rows,call) or next
      edge.merge(origin:proof,types:proof[:types],assignment:write.location.start_offset,
        each:NormalTailGraph.site(row,each),record:"::#{owner}",
        assumes:["standard model in_batches yields Relation of same model","ordinary each yields a record"])
    end
  end
end
