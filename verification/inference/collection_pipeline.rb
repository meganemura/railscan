# frozen_string_literal: true
require_relative "grouped_keys"
require_relative "call_shape"
require_relative "compact_evidence"

module CollectionPipeline
  module_function

  # Rebuild from the root proof on each replay. No path from a live
  # proof means no derived result, even in a forwarding cycle.
  def solve(source,owner,model,rows,boot,detail:nil)
    tree = Prism.parse(source)
    return {} unless tree.success? && boot
    methods = tree.value.statements.body.grep(Prism::ClassNode).select { _1.name.to_s == owner }
      .flat_map { _1.body.body.grep(Prism::DefNode) }.reject(&:receiver).group_by(&:name)
      .filter_map { |name,defs| [name,defs.first] if defs.one? }.to_h
    edges = Hash.new { |h,k| h[k] = [] }
    facts = {}
    methods.each do |name,fn|
      next unless Prism::StatementsNode === fn.body
      root = GroupedKeys.derive(fn,owner,model,rows,boot,normal_only:true)
      if root
        facts[name] = root.merge(path:[name],source:Digest::SHA256.hexdigest(source))
        next
      end
      next unless fn.body.body.one? && CallShape.shape(fn) == [1,0,[],[]]
      op = fn.body.body.first
      next unless CountRegion.ordinary?(op) && !op.arguments && [:first,:last,:compact,:sum].include?(op.name)
      call = op.receiver
      next unless CountRegion.ordinary?(call) && !call.receiver && call.arguments&.arguments&.one?
      next unless RecordFold.local?(call.arguments.arguments.first,fn.parameters.requireds.first.name)
      edges[call.name] << [name,fn,call,op]
    end
    queue = facts.keys
    queue.each do |name|
      input = facts.fetch(name)
      edges.fetch(name,[]).each do |dest,fn,call,op|
        next if facts.key?(dest)
        match = /\A::Array\[(::(?:Integer|String)\??)\]\z/.match(input[:result]) or next
        method = TxNormal.match(call,rows,"::#{owner}##{name}") or next
        dispatch = TxNormal.match(op,rows,"::Array##{op.name}") || CompactEvidence.match(op,source,rows,detail,input[:result]) or next
        element = match[1]
        base = element.delete_suffix("?")
        output = case op.name
        when :first,:last then "#{base}?"
        when :compact then "::Array[#{base}]"
        when :sum
          next unless element == "::Integer"
          "::Integer"
        end
        facts[dest] = {result:output,path:input[:path]+[dest],boot:,source:input[:source],
          sha:Digest::SHA256.hexdigest(fn.slice),witnesses:[method,dispatch],verified:false,
          requires:"exact source dispatch, fresh array, no mutation or override, standard zero-argument array operation"}
        queue << dest
      end
    end
    facts
  end
end
