# frozen_string_literal: true
require_relative "replacement_slice"

# Track origins of reaching definitions; nil in the map denotes lack of
# evidence, distinct from the Ruby value whose type is the string "nil".
module ReplacementJoin
  module_function
  def read(node,state)
    if Prism::LocalVariableReadNode === node && node.depth.zero?
      state[node.name]
    elsif (type = BreakTransfer.literal(node))
      [[node.location.start_offset,type]]
    end
  end

  def walk(body,state,returns,edges,escapes)
    body.each do |stmt|
      pos = stmt.location.start_offset
      case stmt
      when Prism::LocalVariableWriteNode
        throw :unsupported unless stmt.depth.zero?
        value = read(stmt.value,state)
        unless value || Prism::LocalVariableReadNode === stmt.value
          fact = plain_escape?(stmt.value) or throw :unsupported
          if escapes
            escapes << fact
            value = fact[:types].map { |type| [fact[:origin],type] }
          end
        end
        state[stmt.name] = value
        edges << [pos,stmt.name,value]
      when Prism::ReturnNode
        args = stmt.arguments&.arguments || []
        throw :unsupported if args.size > 1
        result = args.empty? ? [[pos,"nil"]] : read(args.first,state)
        throw :unsupported unless result
        returns.concat(result)
        return nil
      when Prism::IfNode, Prism::UnlessNode
        throw :unsupported unless Prism::LocalVariableReadNode === stmt.predicate
        other = Prism::IfNode === stmt ? stmt.subsequent : stmt.else_clause
        rest = Prism::ElseNode === other ? other.statements&.body : [other].compact
        a = walk(stmt.statements&.body || [],state.dup,returns,edges,escapes)
        b = walk(rest || [],state.dup,returns,edges,escapes)
        return nil unless a || b
        state = if a && b
          (a.keys & b.keys).to_h { |k| [k,a[k] && b[k] && (a[k] | b[k])] }
        else
          a || b
        end
        edges << [pos,:join,state.dup]
      else
        throw :unsupported
      end
    end
    state
  end

  def plain_escape?(node)
    Prism::CallNode === node && Prism::BlockNode === node.block &&
      Prism::StatementsNode === node.block.body && Prism::BreakNode === node.block.body.body.first &&
      BreakTransfer.exit_fact(node,nil)
  end

  def derive(fn,standard_iteration:false)
    return unless Prism::StatementsNode === fn.body
    *prefix,last = fn.body.body
    returns = []
    edges = []
    escapes = standard_iteration ? [] : nil
    catch(:unsupported) do
      state = walk(prefix,{},returns,edges,escapes)
      if state
        result = read(last,state) or return
        returns.concat(result)
      end
      return if returns.empty?
      types = returns.map(&:last).uniq
      signature = types.size == 1 ? types.first : "(#{types.join(" | ")})"
      RBS::Parser.parse_type(signature,require_eof:true)
      {escapes:,type:signature,edges:,returns:returns.uniq,verified:false,digest:Digest::SHA256.hexdigest(fn.slice),
        requires:"ordinary literal construction, no concurrent or reflective writes to locals"}
    end
  end
end
