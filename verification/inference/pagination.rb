# frozen_string_literal: true
require_relative "normal_arithmetic"

module Pagination
  module_function

  # Model-preserving relation operations are axioms on normal edges.
  def materialize(node,source,boot,facts,sites,builder)
    return unless boot && facts[:boot] == boot && facts[:source] == Digest::SHA256.hexdigest(source)
    return unless facts[:closed] && facts[:standard] && facts[:model].match?(/\A[A-Z]\w*\z/)
    return unless Prism::CallNode === node && node.name == :to_a && !node.arguments && !node.block && !node.safe_navigation?
    return unless facts[:owners]["to_a"] == "ActiveRecord::Relation"
    chain = []
    cursor = node.receiver
    while Prism::CallNode === cursor
      return unless %i[limit offset].include?(cursor.name) && !cursor.block && !cursor.safe_navigation?
      return unless facts[:owners][cursor.name.to_s] == "ActiveRecord::QueryMethods" && cursor.arguments&.arguments&.one?
      proof = NormalArithmetic.expression(cursor.arguments.arguments.first,boot,sites,builder)
      return unless proof && proof[:normal] == "::Integer"
      chain.unshift([cursor.name,cursor.message_loc.start_offset,proof])
      cursor = cursor.receiver
    end
    return unless Prism::LocalVariableReadNode === cursor && facts[:origin] == cursor.location.start_offset && chain.any?
    tree = Prism.parse(source)
    return unless tree.success?
    fn = tree.value.breadth_first_search do |n|
      Prism::DefNode === n && Prism::StatementsNode === n.body && n.body.body.size == 2 &&
        n.body.body.last.breadth_first_search { |c| c.location.start_offset == node.location.start_offset && c.location.end_offset == node.location.end_offset }
    end
    return unless fn
    seed,send = fn.body.body
    return unless Prism::CallNode === send && !send.receiver && !send.block && send.arguments&.arguments&.one?
    return unless send.arguments.arguments.first.slice == node.slice
    return unless Prism::LocalVariableWriteNode === seed && seed.name == cursor.name
    root = seed.value
    return unless Prism::CallNode === root && root.name == :where && !root.block && !root.safe_navigation? &&
      Prism::ConstantReadNode === root.receiver && root.receiver.slice == facts[:model] && facts[:where] == "ActiveRecord::Querying" &&
      root.arguments&.arguments&.one? && Prism::KeywordHashNode === root.arguments.arguments.first
    filters = root.arguments.arguments.first.elements
    return unless filters.any? && filters.all? do |entry|
      Prism::AssocNode === entry && Prism::SymbolNode === entry.key && Array(facts[:columns]).include?(entry.key.unescaped) &&
        [Prism::StringNode,Prism::SymbolNode,Prism::IntegerNode,Prism::TrueNode,Prism::FalseNode].any? { _1 === entry.value }
    end
    {status: :conditional,normal:"::Array[::#{facts[:model]}]",chain:,facts:,end_site:node.message_loc.start_offset,
     raises:chain.flat_map { _1.last[:raises] },requires:"standard where, limit and offset preserve model, to_a materializes model instances, no extension or override; SQL may fail"}
  end
end
