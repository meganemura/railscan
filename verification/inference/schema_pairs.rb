# frozen_string_literal: true
require_relative "independent_signatures"

module SchemaPairs
  module_function
  TYPES = {string:"::String",text:"::String",float:"::Float",bigint:"::Integer",integer:"::Integer",boolean:"bool",
    datetime:"(::Time | ::ActiveSupport::TimeWithZone)"}.freeze
  def schema(src)
    tree = Prism.parse(src)
    raise unless tree.success?
    out = {}
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::CallNode).each do |table|
      next unless table.name == :create_table && Prism::BlockNode === table.block
      name = table.arguments.arguments.first
      next unless Prism::StringNode === name
      table.block.body.body.grep(Prism::CallNode).each do |col|
        type = TYPES[col.name] or next
        key,opts = col.arguments.arguments
        next unless Prism::StringNode === key
        required = Prism::KeywordHashNode === opts && opts.elements.any? do |pair|
          Prism::AssocNode === pair && pair.key.slice == "null:" && Prism::FalseNode === pair.value
        end
        id = [name.unescaped,key.unescaped]
        raise if out.key?(id)
        out[id] = {type:required ? type : "(#{type} | nil)",offset:col.location.start_offset}
      end
    end
    [Digest::SHA256.hexdigest(src),out]
  end

  def pluck(row,call,bindings,schema)
    return unless Prism::CallNode === call && call.name == :pluck && !call.block && !call.safe_navigation?
    model = if Prism::ConstantReadNode === call.receiver
      call.receiver.name.to_s
    elsif !call.receiver && row[:key][1] == :singleton
      row[:key].first
    end
    table = bindings[model] or return
    args = call.arguments&.arguments
    return unless args && (1..2).cover?(args.size)
    digest,index = schema
    cols = args.map do |arg|
      return unless Prism::SymbolNode === arg
      col = index[[table,arg.unescaped]] or return
      col.merge(name:arg.unescaped)
    end
    values = cols.map { _1[:type] }
    type = values.one? ? values.first : "[#{values.join(', ')}]"
    {source:NormalTailGraph.site(row,call),model:,table:,digest:,cols:,type:"::Array[#{type}]",verified:false,
      assumes:["boot table and casts match schema","direct synchronous model pluck, no joins or loaded drafts",
        "exact dispatch; schema enforced on stored values"]}
  end

  def solve(rows,bindings,schema)
    facts = []
    seeds = {}
    blocks = []
    rows.each do |key,row|
      nodes = [row[:fn]]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.grep(Prism::CallNode).each do |op|
        fact = pluck(row,op,bindings,schema)
        facts << fact if fact
        next unless %i[map to_h].include?(op.name) && !op.arguments && !op.safe_navigation?
        from = pluck(row,op.receiver,bindings,schema) or next
        types = from[:cols].map { _1[:type] }
        if op.name == :map && Prism::BlockNode === op.block
          args = op.block.parameters
          next unless Prism::BlockParametersNode === args && args.parameters
          params = args.parameters.compact_child_nodes
          next unless params.size == types.size && params.all? { Prism::RequiredParameterNode === _1 }
          blocks << from.merge(site:NormalTailGraph.site(row,op),params:params.map(&:name).zip(types))
        elsif op.name == :to_h && !op.block && types.size == 2 && NormalTailGraph.tail(row) == op
          seeds[key] = row.except(:fn).merge(origin:from,types:["::Hash[#{types.join(', ')}]"],verified:false)
        end
      end
    end
    [facts,blocks,seeds]
  end
end
