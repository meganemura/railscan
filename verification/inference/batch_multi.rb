# frozen_string_literal: true
require_relative "batch_projection"

# Partial field evidence for adjacent local binding + iteration. Match
# the actual binding depth, not just the text of the receiver.
module BatchMulti
  module_function

  def shape(bind,loop_call)
    return unless Prism::LocalVariableWriteNode === bind && bind.depth.zero?
    producer = bind.value
    return unless CountRegion.ordinary?(producer) && Prism::ConstantReadNode === producer.receiver
    return unless Prism::CallNode === loop_call && loop_call.name == :each && !loop_call.arguments && !loop_call.safe_navigation?
    block = loop_call.block
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters && block.parameters.locals.empty?
    params = block.parameters.parameters
    return unless params && params.requireds.one? && params.requireds == params.compact_child_nodes
    param = params.requireds.first
    return unless Prism::RequiredParameterNode === param && param.name != bind.name
    return unless Prism::StatementsNode === block.body
    statements = block.body.body
    return unless [1,3].include?(statements.size)
    assignment = statements.last
    return unless Prism::MultiWriteNode === assignment && !assignment.rest && assignment.rights.empty?
    access = assignment.value
    return unless Prism::CallNode === access && access.name == :values_at && !access.block
    guard = nil
    if statements.size == 3
      record,guard = statements
      return unless Prism::LocalVariableWriteNode === record && record.depth.zero? && record.name != param.name
      return unless Prism::UnlessNode === guard && !guard.else_clause && RecordFold.local?(guard.predicate,record.name)
      return unless guard.statements&.body&.one? && Prism::NextNode === guard.statements.body.first
      return unless !access.safe_navigation? && RecordFold.local?(access.receiver,record.name)
      lookup = record.value
    else
      return unless access.safe_navigation?
      lookup = access.receiver
    end
    return unless CountRegion.ordinary?(lookup) && lookup.name == :[] && lookup.arguments&.arguments&.one?
    local = lookup.receiver
    return unless Prism::LocalVariableReadNode === local && local.name == bind.name && local.depth == 1
    key = lookup.arguments.arguments.first
    return unless CountRegion.ordinary?(key) && RecordFold.local?(key.receiver,param.name) && !key.arguments
    keys = access.arguments&.arguments
    return unless keys && keys.size == assignment.lefts.size && keys.all? { Prism::SymbolNode === _1 }
    return unless assignment.lefts.all? { Prism::CallTargetNode === _1 && RecordFold.local?(_1.receiver,param.name) && !_1.safe_navigation? }
    nodes = [loop_call]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    return unless nodes.select { _1.type.to_s.start_with?("local_variable_") && _1.name == bind.name } == [local]
    {producer:,lookup:,access:,assignment:,guard:,loop_call:,key:,keys:keys.map(&:unescaped)}
  end

  def sites(source)
    tree = Prism.parse(source)
    return [] unless tree.success?
    nodes = [tree.value]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    nodes.grep(Prism::StatementsNode).flat_map { |s| s.body.each_cons(2).filter_map { |a,b| shape(a,b) } }
  end

  def replay(source,rows,raw,schema,table,model,boot,producer_rows,run_boot)
    facts = BatchProjection.analyze(raw,schema,table,model,boot,producer_rows,run_boot) or return
    sites(source).filter_map do |site|
      producer = site[:producer]
      next unless producer.receiver.name.to_s == model["name"]
      origins = facts.select { _1[:name] == producer.name }
      next unless origins.one?
      origin = origins.first
      edge = TxNormal.match(producer,rows,"::#{model["name"]}.#{producer.name}") or next
      lookup = TxNormal.match(site[:lookup],rows,"::Hash#[]") or next
      hits = rows.select { _1[:name].to_s == "values_at" && _1[:line] == site[:access].message_loc.start_line }
      next unless hits.one? && [[],["::Hash#values_at"]].include?(hits.first[:reached])
      slots = site[:assignment].lefts.zip(site[:keys]).map do |target,key|
        evidence = origin[:fields][key]
        {writer:target.name,offset:target.location.start_offset,key:,hit:evidence&.dig(:on_hit),
         missing:site[:guard] ? :next : "nil",operand:evidence&.dig(site[:guard] ? :on_hit : :on_lookup)}
      end
      {guard:site[:guard]&.location&.start_offset,source:Digest::SHA256.hexdigest(source),origin:,edge:,lookup:,slots:,observed:hits.first[:reached],
       verified:false,requires:"standard values_at and multiple assignment; normal path reaching each write; no hidden local rebinding or prior mutation"}
    end
  end
end
