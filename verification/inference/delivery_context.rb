# frozen_string_literal: true
require_relative "tail_composition"

# Path-local argument facts. Never feed these into global method signatures.
module DeliveryContext
  module_function

  def formal(row)
    params = row&.dig(:fn)&.parameters&.compact_child_nodes
    params.first.name if params&.one? && Prism::RequiredParameterNode === params.first
  end

  def calls(row)
    body = row[:fn].body
    return [] unless Prism::StatementsNode === body
    body.body.flat_map do |n|
      Prism::IfNode === n ? [n.predicate,*n.statements&.body] : [n]
    end.grep(Prism::CallNode).select do |n|
      Prism::ConstantReadNode === n.receiver && !n.block && !n.safe_navigation? &&
        !n.attribute_write? && n.arguments&.arguments&.one?
    end
  end

  def derive(rows,models,contracts,omit:[])
    _,_,returns = TailComposition.solve(rows,models,contracts,omit:)
    facts = []
    rows.each do |(owner,kind,_),sender|
      next unless models.include?(owner) && kind == :instance
      calls(sender).each do |op|
        next unless op.name == :perform_later && Prism::SelfNode === op.arguments.arguments.first
        job = rows[[op.receiver.name.to_s,:instance,:perform]]
        name = formal(job) or next
        context = {source:sender[:key],enqueue:NormalTailGraph.site(sender,op),
          type:"::#{owner}",verified:false,scope:"successful delivery only",
          assumes:["no reflective local mutation","exact model self and constant resolution","standard ActiveJob enqueue and callback chain",
            "persisted GlobalID round trips to same model class","dispatch and argument binding exact at each site"]}
        facts << context.merge(target:job.except(:fn),parameter:name,returns:returns[job[:key]])
        next if job[:fn].breadth_first_search { |n| n.type.to_s.match?(/write|target|block_node|binding|lambda|def_node/) && n != job[:fn] }
        calls(job).each do |call|
          arg = call.arguments.arguments.first
          next unless Prism::LocalVariableReadNode === arg && arg.name == name
          dest = rows[[call.receiver.name.to_s,:singleton,call.name]]
          param = formal(dest) or next
          facts << context.merge(via:NormalTailGraph.site(job,call),job:job[:key],target:dest.except(:fn),
            parameter:param,returns:returns[dest[:key]])
        end
      end
    end
    facts
  end
end
