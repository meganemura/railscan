# frozen_string_literal: true
require_relative "histogram"

module HistogramAlias
  module_function

  # Every accepted local denotes the single fresh ranking or its last
  # pair, possibly nil. Unsupported effects invalidate the entire path.
  def derive(fn,producer,owner,model,rows,boot,standard_tuple:false,recompute:false)
    return unless !fn.receiver && Prism::StatementsNode === fn.body
    params = fn.parameters
    return if params && (params.requireds != params.compact_child_nodes || !params.requireds.all? { Prism::RequiredParameterNode === _1 })
    trace = Histogram.traversal(producer,owner,model,rows,boot) or return
    ops = fn.body.body
    binding = ops.first
    return unless Prism::LocalVariableWriteNode === binding && binding.depth.zero?
    source = binding.value
    return unless CountRegion.ordinary?(source) && !source.receiver && !source.arguments && source.name == producer.name
    edge = TxNormal.match(source,rows,"::#{owner}##{producer.name}") or return
    env = {binding.name=>:rows}
    effects = []
    states = [[2,"::Integer"]]
    ops[1...-1].each do |node|
      if Prism::LocalVariableWriteNode === node && node.depth.zero?
        value = node.value
        if Prism::LocalVariableReadNode === value && value.depth.zero?
          kind = env[value.name] or return
        else
          return unless last?(value,env,:rows,rows)
          kind = :pair
        end
        env[node.name] = kind
        effects << [node.location.start_offset,node.name,kind]
        next
      end
      return unless Prism::IfNode === node && !node.subsequent && node.statements&.body&.one?
      test = node.predicate
      conditional = Prism::AndNode === test
      if conditional
        return unless Prism::LocalVariableReadNode === test.right && params&.requireds&.any? { _1.name == test.right.name }
        test = test.left
      end
      return unless Prism::LocalVariableReadNode === test && test.depth.zero? && env[test.name] == :pair
      write = node.statements.body.first
      return unless CountRegion.ordinary?(write) && write.name == :[]= && RecordFold.local?(write.receiver,test.name)
      args = write.arguments&.arguments
      return unless args&.size == 2 && Prism::IntegerNode === args.first
      return unless [Prism::SymbolNode,Prism::IntegerNode,Prism::NilNode].include?(args.last.class)
      unless TxNormal.match(write,rows,"::Array#[]=")
        matches = rows.select { _1[:line] == write.message_loc.start_line && _1[:name].to_s == "[]=" }
        return unless standard_tuple && matches.one? && matches.first[:reached] == [] && matches.first[:kind].to_s == "typed"
        tuple = RBS::Parser.parse_type(matches.first[:receiver_type].to_s) rescue nil
        return unless RBS::Types::Tuple === tuple && tuple.types.size == 2
        effects << [write.location.start_offset,test.name,:assumed_array_writer]
      end
      taken = states.map do |length,previous|
        index = args.first.value
        index += length if index.negative?
        return if index.negative?
        next [length,previous] if index < length-1
        return unless recompute
        type = case args.last
        when Prism::SymbolNode then "::Symbol"
        when Prism::IntegerNode then "::Integer"
        when Prism::NilNode then "nil"
        end
        [index+1,type]
      end
      states = conditional ? states | taken : taken.uniq
      effects << [write.location.start_offset,test.name,conditional ? :join : :update,states]
    end
    types = states.map(&:last).uniq - ["nil"]
    result = case types.size
    when 0 then "nil"
    when 1 then "#{types.first}?"
    else "(#{types.join(" | ")})?"
    end
    return unless last?(ops.last,env,:pair,rows)
    {result:,trace:,edge:,effects:,sha:Digest::SHA256.hexdigest(fn.slice),verified:false,
      requires:"fresh array of pairs, standard Array#last and []=, no external aliases or reentrant mutation"}
  end

  def last?(call,env,kind,rows)
    return unless Prism::CallNode === call && call.name == :last && call.safe_navigation? && !call.arguments && !call.block
    local = call.receiver
    return unless Prism::LocalVariableReadNode === local && local.depth.zero? && env[local.name] == kind
    sites = rows.select { _1[:line] == call.message_loc.start_line && _1[:name].to_s == "last" }
    sites.one? && [[],["::Array#last"]].include?(sites.first[:reached])
  end
end
