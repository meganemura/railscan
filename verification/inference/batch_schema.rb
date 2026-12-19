# frozen_string_literal: true
require_relative "batch_assign"

# Source-only hypotheses. Never populate boot facts from schema.rb.
module BatchSchema
  module_function

  def columns(schema,table)
    parsed = Prism.parse(schema)
    return unless parsed.success?
    nodes = [parsed.value]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    defs = nodes.grep(Prism::CallNode).select do |n|
      arg = n.arguments&.arguments&.first
      n.name == :create_table && Prism::StringNode === arg && arg.unescaped == table
    end
    return unless defs.one?
    block = defs.first.block
    return unless Prism::BlockNode === block && Prism::StatementsNode === block.body
    var = block.parameters&.parameters&.requireds&.first
    return unless Prism::RequiredParameterNode === var
    entries = {}
    options = defs.first.arguments.arguments.drop(1)
    if options.all? { |opts| Prism::KeywordHashNode === opts && opts.elements.all? { |pair| Prism::AssocNode === pair && Prism::SymbolNode === pair.key && %w[force charset collation].include?(pair.key.unescaped) } }
      entries["id"] = {line:defs.first.location.start_line,type:"::Integer",implicit:true}
    end
    block.body.body.each do |decl|
      return unless CountRegion.ordinary?(decl) && RecordFold.local?(decl.receiver,var.name)
      next if decl.name == :index
      next if decl.name == :timestamps && !decl.arguments
      args = decl.arguments&.arguments
      return unless args && (1..2).cover?(args.size) && Prism::StringNode === args.first
      name = args.first.unescaped
      return if entries.key?(name)
      opts = args.last if args.size == 2
      return if opts && !(Prism::KeywordHashNode === opts)
      nullable = true
      opts&.elements&.each do |pair|
        return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
        nullable = !(Prism::FalseNode === pair.value) if pair.key.unescaped == "null"
      end
      base = {integer:"::Integer",bigint:"::Integer",string:"::String"}[decl.name]
      entries[name] = {line:decl.location.start_line,type:base && (nullable ? "#{base}?" : base)}
    end
    entries
  end

  def hypothesis(fn,owner,columns)
    plan = BatchFold.shape(fn,owner) or return
    call = plan[:call]
    params = call.block.parameters&.parameters
    return unless params && params.compact_child_nodes == params.requireds &&
      params.requireds.all? { Prism::RequiredParameterNode === _1 }
    return unless params.requireds.size == (plan[:item] ? 1 : 2)
    item,memo = params.requireds.map(&:name)
    return unless Prism::StatementsNode === call.block.body && call.block.body.body.one?
    write = call.block.body.body.first
    return unless CountRegion.ordinary?(write) && write.name == :[]= && write.arguments&.arguments&.size == 2
    return unless Prism::LocalVariableReadNode === write.receiver && write.receiver.name == (memo || plan[:memo]) &&
      write.receiver.depth == (memo ? 0 : 1)
    projection = plan[:select]&.arguments&.arguments&.map(&:unescaped)
    dependencies = []
    reader = lambda do |expr|
      next unless CountRegion.ordinary?(expr) && RecordFold.local?(expr.receiver,item) && !expr.arguments
      name = expr.name.to_s
      next if projection && !projection.include?(name)
      field = columns[name] or next
      dependencies << [expr.location.start_line,owner,name,field]
      field[:type]
    end
    key,record = write.arguments.arguments
    kt = reader.call(key) or return
    return unless Prism::HashNode === record && !record.elements.empty?
    fields = {}
    record.elements.each do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
      label = pair.key.unescaped
      return unless label.match?(/\A[a-z_]\w*\z/) && !fields.key?(label)
      fields[label] = reader.call(pair.value) or return
    end
    rt = "{ " + fields.map { |k,v| "#{k}: #{v}" }.join(", ") + " }"
    RBS::Parser.parse_type(rt)
    {result:"::Hash[#{kt}, #{rt}]",lookup:"#{rt}?",dependencies:,method:fn.name,
     sha:Digest::SHA256.hexdigest(fn.slice),verified:false,boot:nil,
     requires:"table mapping, current schema, saved rows, reader and normalizer agreement, exact relation dispatch and iteration, no alternate writes"}
  end
end
