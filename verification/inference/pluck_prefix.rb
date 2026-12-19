# frozen_string_literal: true
require "prism"
require "digest"
require "rbs"

module PluckPrefix
  module_function

  # Alternatives remain separate until the entire tuple has been built.
  def numeric(node,row,fetch)
    case node
    when Prism::IntegerNode then ["::Integer"]
    when Prism::LocalVariableReadNode
      row.key?(node.name) ? [row[node.name]] : nil
    when Prism::ParenthesesNode
      return unless Prism::StatementsNode === node.body && node.body.body.one?
      numeric(node.body.body.first,row,fetch)
    when Prism::OrNode
      left = numeric(node.left,row,fetch)
      return unless left
      return left unless left.include?("nil")
      right = numeric(node.right,row,fetch)
      right && (left - ["nil"] | right)
    else
      if Prism::ConstantReadNode === node
        return ["::Integer"] if fetch.call(node,:constant)&.fetch(:type,nil) == "::Integer"
        return
      end
      if Prism::CallNode === node && !node.arguments && !node.block && !node.safe_navigation? && node.receiver
        if node.name == :count && Prism::LocalVariableReadNode === node.receiver
          premise = fetch.call(node.receiver,:receiver)
          return ["::Integer"] if premise && premise[:exact] == "::Array" && premise[:dispatch] == ["Array#count"]
        elsif node.name == :succ
          return ["::Integer"] if numeric(node.receiver,row,fetch) == ["::Integer"]
        end
      end
      if (fact = fetch.call(node,:nullable_number))
        return [fact[:type],"nil"] if %w[::Float ::Integer].include?(fact[:type])
        return
      end
      return ["::Integer"] if fetch.call(node,:step)&.fetch(:type,nil) == "::Integer"
      return unless Prism::CallNode === node && !node.safe_navigation? && !node.block &&
        [:+,:-,:*].include?(node.name) && node.arguments&.arguments&.one?
      lhs = numeric(node.receiver,row,fetch)
      rhs = numeric(node.arguments.arguments.first,row,fetch)
      return unless lhs && rhs && !(lhs + rhs).include?("nil")
      lhs.product(rhs).map { _1.include?("::Float") ? "::Float" : "::Integer" }.uniq
    end
  end

  # Site contracts refer to entire expressions, including receiver dispatch.

  def solve(fn,boot,sites)
    return unless boot && Prism::StatementsNode === fn.body
    write,*updates,tail = fn.body.body
    branch = fn.body.body[-2]
    if Prism::IfNode === branch && Prism::ElseNode === branch.subsequent
      return unless fn.body.body[0...-2].all? { Prism::LocalVariableWriteNode === _1 }
      return if fn.body.breadth_first_search { |n| %i[return_node block_node lambda_node def_node begin_node].include?(n.type) }
      return unless branch.statements && branch.subsequent.statements
      first_arm = branch.statements.body
      write,*updates = branch.subsequent.statements.body
    end
    return unless Prism::MultiWriteNode === write && !write.rest && write.rights.empty?
    return unless write.lefts.all? { Prism::LocalVariableTargetNode === _1 }
    names = write.lefts.map(&:name)
    return unless names.uniq.size == names.size && Prism::ArrayNode === tail
    return unless tail.elements.all? { Prism::LocalVariableReadNode === _1 && names.include?(_1.name) }
    sha = Digest::SHA256.hexdigest(fn.slice)
    fetch = lambda do |node,role|
      row = sites[node.location.start_offset]
      row if row && row[:boot] == boot && row[:source] == sha && row[:role] == role &&
        row[:hold] == [] && row[:dependencies]&.any? && row[:end] == node.location.end_offset
    end
    call = write.value
    return unless Prism::CallNode === call && call.name == :pluck && !call.block && !call.safe_navigation? &&
      call.arguments&.arguments&.one? && Prism::SymbolNode === call.arguments.arguments.first
    source = fetch.call(call,:pluck)
    return unless source && source[:nonnull] && %w[::Float ::Integer].include?(source[:type])
    rows = (0..names.size).map { |n| names.each_with_index.to_h { |name,i| [name,i < n ? source[:type] : "nil"] } }
    failures = []
    updates.each do |update|
      return unless Prism::LocalVariableOrWriteNode === update && names.include?(update.name)
      expr = update.value
      if (fact = fetch.call(expr,:nullable_number))
        return unless fact[:type] == source[:type]
        rows = rows.flat_map do |row|
          row[update.name] == "nil" ? [row,row.merge(update.name=>fact[:type])] : [row]
        end.uniq
      elsif Prism::CallNode === expr && expr.name == :+ && !expr.block && !expr.safe_navigation? &&
          Prism::LocalVariableReadNode === expr.receiver && names.include?(expr.receiver.name) &&
          expr.arguments&.arguments&.one?
        step = expr.arguments.arguments.first
        return unless numeric(step,{},fetch) == ["::Integer"] || fetch.call(step,:step)&.fetch(:type,nil) == "::Integer"
        rows = rows.filter_map do |row|
          next row unless row[update.name] == "nil"
          if row[expr.receiver.name] == "nil"
            failures << [expr.location.start_offset,row,:NoMethodError]
            next
          end
          row.merge(update.name=>source[:type])
        end.uniq
      else
        return
      end
    end
    return if rows.empty?
    excluded = nil
    if first_arm && (bound = fetch.call(branch.predicate,:nonempty)) &&
        bound[:minimum].positive? && bound[:dispatch] == ["Array#empty?"] &&
        Prism::CallNode === branch.predicate && branch.predicate.name == :empty?
      excluded = {range:[branch.statements.location.start_offset,branch.statements.location.end_offset],bound:}
      first_arm = nil
    end
    if first_arm
      states = [{}]
      first_arm.each do |stmt|
        return unless Prism::LocalVariableWriteNode === stmt && names.include?(stmt.name)
        states = states.flat_map do |row|
          values = numeric(stmt.value,row,fetch)
          return unless values
          values.map { |value| row.merge(stmt.name=>value) }
        end.uniq
      end
      return unless states.all? { |row| (names-row.keys).empty? }
      rows |= states
    end
    tuples = rows.map { |row| tail.elements.map { row.fetch(_1.name) } }.uniq
    types = tuples.transpose.map { _1.uniq.sort.join(" | ") }
    type = tuples.map { |tuple| "[#{tuple.join(', ')}]" }.join(" | ")
    RBS::Parser.parse_type(type)
    {type:,excluded:,boot:,sha:,method:fn.name,tuples:,columns:types,sites:Marshal.load(Marshal.dump(sites)),rows:,failures:,verified:false,
      requires:"normal exits, stable standard numeric arithmetic, Integer#succ and Array#count and nil dispatch, non-null scalar pluck, pure fallback without local writes or nonlocal control"}
  end
end
