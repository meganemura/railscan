# frozen_string_literal: true
require_relative "option_stability"

module OptionAlias
  module_function

  # State maps each local to a set of allocation offsets or nil (unknown).
  # Paths containing a call through any alias reject the whole proof.
  def evaluate(body,state,events,owner)
    body.each do |node|
      case node
      when Prism::LocalVariableWriteNode
        rhs = node.value
        return unless node.depth.zero?
        keys = if Prism::LocalVariableReadNode === rhs && rhs.depth.zero?
          state.fetch(rhs.name,[nil])
        elsif Prism::CallNode === rhs && rhs.name == :new && rhs.receiver&.slice == owner &&
            !rhs.safe_navigation? && !rhs.block && rhs.arguments&.arguments&.one? &&
            OptionPhase.literal(rhs.arguments.arguments.first,"")
          [rhs.location.start_offset]
        elsif Prism::NilNode === rhs
          [nil]
        else
          return
        end
        state[node.name] = keys
        events << {at:node.location.start_offset,local:node.name,keys:}
      when Prism::IfNode
        return unless Prism::LocalVariableReadNode === node.predicate && node.statements &&
          (!node.subsequent || Prism::ElseNode === node.subsequent)
        left = evaluate(node.statements.body,state.dup,events,owner) or return
        right = evaluate(node.subsequent&.statements&.body.to_a,state.dup,events,owner) or return
        state = (left.keys | right.keys).to_h { |k| [k,left.fetch(k,[nil]) | right.fetch(k,[nil])] }
      else
        return
      end
    end
    state
  end

  def prove(source,method,boot,proofs)
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?
    host = tree.value.statements.body.first
    return unless Prism::ClassNode === host && Prism::StatementsNode === host.body
    defs = host.body.body.grep(Prism::DefNode).select { Prism::SelfNode === _1.receiver && _1.name == method }
    return unless defs.one? && Prism::StatementsNode === defs.first.body
    *body,tail = defs.first.body.body
    return unless Prism::CallNode === tail && !tail.arguments && !tail.block &&
      !tail.safe_navigation? && Prism::LocalVariableReadNode === tail.receiver
    events = []
    state = evaluate(body,{},events,host.constant_path.slice) or return
    origins = state[tail.receiver.name]
    return unless origins&.any? && !origins.include?(nil)
    rows = origins.map do |at|
      evidence = proofs[[at,tail.name]] or return
      return unless evidence[:site] == [tail.location.start_offset,tail.location.end_offset] && evidence[:boot] == boot &&
        evidence[:source] == Digest::SHA256.hexdigest(source) && evidence[:target] == "#{host.constant_path.slice}##{tail.name}" &&
        evidence[:complete] && evidence[:normal]&.match?(/\A:[a-z_]\w*\z/) && evidence[:id]
      evidence
    end
    {type:rows.map { _1[:normal] }.uniq.sort.join(" | "),rows:,events:,origins:,
      status: :conditional,premise:"fresh instances, local aliases only, stable proof for each origin at final read"}
  end
end

module OptionAlias
  module_function

  def solve(source,method,edge,core)
    parsed = Prism.parse(source)
    return unless parsed.success?
    nodes = [parsed.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    calls = nodes.grep(Prism::CallNode)
    tail = calls.find { _1.location.start_offset == edge[:start] && _1.location.end_offset == edge[:end] } or return
    proofs = {}
    calls.select { _1.name == :new }.each do |factory|
      at = factory.location.start_offset
      fact = OptionStability.inspect_edge(source,edge.merge(allocation:at),core) or next
      phase = OptionPhase.derive(source,core[:boot],fact) or next
      next unless phase[:subject] == :allocation
      proofs[[at,tail.name]] = {site:[edge[:start],edge[:end]],boot:core[:boot],source:edge[:sha],target:edge[:targets].last,
        complete:true,normal:phase[:result],id:core[:id],phase:}
    end
    prove(source,method,core[:boot],proofs)
  end
end
