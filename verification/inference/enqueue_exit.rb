# frozen_string_literal: true

module EnqueueExit
  DECL = "::ActiveJob::Enqueuing::ClassMethods#perform_later"
  module_function

  def derive(row,positions,calls,jobs)
    owner,kind,name = row[:key]
    return unless kind == :instance && row[:types]&.last == "untyped" && name != :initialize
    body = row[:node].body
    return unless Prism::StatementsNode === body
    op = body.body.last
    nullable = Prism::IfNode === op
    if nullable
      return if op.subsequent || !op.statements&.body&.one?
      op = op.statements.body.first
    end
    return unless CountRegion.ordinary?(op) && op.name == :perform_later && Prism::ConstantReadNode === op.receiver
    nodes = [body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? { |n| [:def_node,:lambda_node,:block_node,:begin_node,:yield_node,:break_node,:next_node,:redo_node,:retry_node].include?(n.type) }
    exits = nodes.grep(Prism::ReturnNode)
    exits.each do |ret|
      args = ret.arguments&.arguments || []
      next if args.one? && Prism::FalseNode === args.first
      return unless args.empty? || (args.one? && Prism::NilNode === args.first)
      nullable = true
    end
    target = "::#{op.receiver.name}"
    job = jobs[target]
    return unless job && ArrayReader.reached?(positions,row[:path],op,DECL)
    hits = calls.select { _1.name == "perform_later" && _1.path == row[:path] && _1.line == op.location.start_line }
    return unless hits.one?
    site = hits.first
    return unless site.kind == "typed" && site.reached == [DECL] && site.receiver_type == "singleton(#{target})"
    type = nullable ? "(#{target} | false | nil)" : "(#{target} | false)"
    [[owner,:return,name],type,{source:row.values_at(:key,:path,:site,:sha),site:site.to_h,chain:job[:chain],
      tail:op.location.start_offset,nullable:,early:exits.map(&:slice),axiom:[DECL,"job instance or false on normal completion"],
      requires:"standard ActiveJob instantiation and enqueue including transaction deferral, stable dispatch; recheck on contract, class or source changes"}]
  end

  def solve(rows,positions,calls,jobs)
    updates = {}
    proof = []
    rows.each do |row|
      key,type,origin = derive(row,positions,calls,jobs)
      next unless key
      updates[key] = type
      proof << origin
    end
    [updates,proof]
  end
end
