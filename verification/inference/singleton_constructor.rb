# frozen_string_literal: true

module SingletonConstructor
  module_function

  def origin(rows,call)
    candidates = rows.select { |row| row[:path] == call.path && row[:key][1] == :singleton &&
      row[:node].location.start_line <= call.line && row[:node].location.end_line >= call.line }
    return unless candidates.one?
    row = candidates.first
    nodes = [row[:node].body].compact
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? { |n| [:block_node,:lambda_node,:class_node,:module_node,:def_node,:singleton_class_node].include?(n.type) }
    news = nodes.grep(Prism::CallNode).select { _1.name == :new && _1.location.start_line == call.line }
    return unless news.one? && CountRegion.ordinary?(news.first)
    args = news.first.arguments&.arguments
    return unless args&.one? && Prism::SelfNode === args.first
    row.values_at(:key,:path,:sha,:site)
  end

  def solve(rows,calls,hosts,spaces,storage)
    updates = {}
    proof = []
    return [updates,proof] if calls.any? { _1.receiver && !_1.receiver_type.to_s.match?(/\Asingleton\(::[\w:]+\)\z/) }
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && name == :initialize && row[:types]&.first == "untyped"
      next if hosts.include?(owner.delete_prefix("::"))
      ns = spaces[owner.delete_prefix("::")]
      next unless ns&.one? && ns.first["kind"] == "class" && ns.first["prepends"].empty?
      defs = ns.first.fetch("defined_methods")
      next if defs.any? { _1["singleton"] && _1["name"] == "new" }
      args = row[:node].parameters&.compact_child_nodes
      next unless args&.one? && Prism::RequiredParameterNode === args.first
      next unless defs.one? { _1["name"] == "initialize" && _1["parameters"] == [["req",args.first.name.to_s]] }
      incoming = calls.select { _1.receiver_type == "singleton(#{owner})" || _1.reached.include?("#{owner}.new") }
      next unless incoming.any? && incoming.all? { _1.kind == "typed" && _1.receiver_type == "singleton(#{owner})" &&
        _1.reached == ["#{owner}.new"] && !_1.spread }
      origins = incoming.map { origin(rows,_1) }
      next if origins.any?(&:nil?)
      sources = origins.map { _1.first.first }.uniq
      next unless sources.one? && spaces[sources.first.delete_prefix("::")]&.one?
      type = "singleton(#{sources.first})"
      updates[[owner,:constructor,0]] = type
      proof << {owner:,origins:,type:,calls:incoming.map(&:to_h),init:row.values_at(:path,:sha,:site),
        requires:"all historical and external new/initialize calls covered, ordinary class self including subclasses, no hidden writes or overriding constructors"}
      body = row[:node].body
      next unless Prism::StatementsNode === body
      write = body.body.first
      next unless Prism::InstanceVariableWriteNode === write && Prism::LocalVariableReadNode === write.value && write.value.name == args.first.name
      field = write.name
      next unless storage[[owner,:instance,field]].empty?
      next if defs.any? { _1["name"] == "#{field.to_s.delete_prefix('@')}=" }
      local = rows.select { _1[:key].take(2) == [owner,:instance] }
      nodes = local.map { _1[:node] }
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      next if nodes.grep(Prism::CallNode).any? { [:instance_variable_set,:eval,:binding].include?(_1.name) }
      next unless nodes.select { |n| n.respond_to?(:name) && n.name == field && !(Prism::InstanceVariableReadNode === n) } == [write]
      updates[[owner,:ivar,field]] = "(#{type})?"
      proof.last.merge!(field:,write:write.location.start_offset,initial:"nil",sources:local.map { _1.values_at(:path,:sha) }.uniq)
    end
    [updates,proof]
  end
end
