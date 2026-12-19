# frozen_string_literal: true
module ChainExit
  module_function

  # Extract a normal exit and its optional nil edge. The return guard must
  # be a direct read so its evaluation cannot itself exit the method.
  def tail(row)
    body = row[:node].body
    return unless Prism::StatementsNode === body
    if body.body.size == 2
      first,last = body.body
      if Prism::UnlessNode === first && !first.else_clause && first.statements&.body&.one? &&
          Prism::LocalVariableReadNode === first.predicate && Prism::InstanceVariableWriteNode === last
        ret = first.statements.body.first
        if Prism::ReturnNode === ret && ret.arguments&.arguments&.one? && Prism::NilNode === ret.arguments.arguments.first &&
            !last.breadth_first_search { |n| %i[return_node break_node next_node block_node begin_node lambda_node def_node].include?(n.type) }
          return [last,true]
        end
      end
    end
    AssignmentExit.tail(row)
  end

  def solve(rows,positions,models,index,existing)
    pending = []
    definitions = rows.group_by { _1[:key] }
    rows.each do |row|
      owner,kind,id = row[:key]
      key = [owner,:return,id]
      next unless kind == :instance && id != :initialize && row[:types]&.last == "untyped"
      next if existing.key?(key) || !definitions[row[:key]].one?
      write,guarded = tail(row)
      next unless write && CountRegion.ordinary?(write.value)
      call = write.value
      source = row.values_at(:key,:sha,:path,:site)
      edge = {key:,source:,offset:write.location.start_offset,guarded:}
      if (factory = GroupFactory.resolve(call,row,models,positions))
        klass,witness = factory
        # Preserve the generated unsaved interface for nullable readers.
        methods = index[[klass,:singleton,:find_or_initialize_by]]
        next unless methods&.one?
        type = "#{klass} & #{klass}::_Unsaved"
        returns = methods.first.last.overloads.map { _1.method_type.type.return_type.to_s }.uniq
        next unless returns == [type]
        pending << edge.merge(seed:type,witness:,returns:)
      elsif !call.receiver && (!call.arguments || call.arguments.arguments.all? { Prism::LocalVariableReadNode === _1 })
        site = ConstructorBranches.hit(positions,row,call,call.name.to_s,"#{owner}##{call.name}")
        next unless site
        pending << edge.merge(target:[owner,:return,call.name],site:)
      end
    end

    # Each vertex has a single normal producer, possibly with a nil exit.
    # A cycle without a producer stays pending. Rebuild from scratch on replay.
    propagate(pending)
  end

  def propagate(edges)
    claims = {}
    proofs = []
    queue = []
    uses = Hash.new { |h,k| h[k] = [] }
    edges.each do |edge|
      if edge[:seed]
        queue << [edge,0]
      else
        uses[edge.fetch(:target)] << edge
      end
    end
    queue.each do |edge,depth|
      key = edge.fetch(:key)
      raise "duplicate exit" if claims.key?(key)
      value = edge[:seed] || claims.fetch(edge[:target])
      value = "(#{value})?" if edge[:guarded] && !value.end_with?("?")
      claims[key] = value
      proofs << edge.merge(depth:,requires:"normal assignment result; stable self dispatch and model lookup; revoke on RBS, source, boot or target change")
      uses.fetch(key,[]).each { |consumer| queue << [consumer,depth+1] }
    end
    [claims,proofs]
  end
end
