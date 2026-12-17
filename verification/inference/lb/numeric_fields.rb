# frozen_string_literal: true

module NumericFields
  module_function

  # The initial integer conversion is a conditional contract on the
  # *normal* return of a standard scalar conversion. There is no
  # assumption that an arbitrary public parameter has an integer type.
  def origins(ctor,local,field)
    roots = local.map { _1[:node] }
    roots.each { roots.concat(_1.compact_child_nodes) }
    writes = roots.select do |n|
      n.respond_to?(:name) && n.name == field && !(Prism::InstanceVariableReadNode === n)
    end
    return unless writes.size > 1 && writes.all? { Prism::InstanceVariableWriteNode === _1 }
    sites = writes.map do |write|
      rhs = write.value
      if Prism::IntegerNode === rhs
        {literal:rhs.value,offset:write.location.start_offset}
      elsif Prism::CallNode === rhs && rhs.name == :to_i && !rhs.arguments && !rhs.block && !rhs.safe_navigation? &&
          ctor[:node].body.body.include?(write) && (key = OptionDomain.lookup(rhs.receiver)) &&
          ctor[:node].parameters&.requireds&.any? { Prism::RequiredParameterNode === _1 && _1.name == key.first }
        {key:,offset:write.location.start_offset,conversion:rhs.slice}
      end
    end
    sites if sites.all? && sites.any? { _1[:key] }
  end

  def solve(rows,spaces,storage)
    fields = {}
    evidence = []
    rows.each do |ctor|
      owner,kind,name = ctor[:key]
      next unless kind == :instance && name == :initialize && ctor[:member] && Prism::StatementsNode === ctor[:node].body
      ns = spaces[owner.delete_prefix("::")]
      next unless ns&.one? && ns.first["prepends"] == []
      local = rows.select { _1[:key].take(2) == [owner,:instance] }
      ctor[:node].body.body.grep(Prism::InstanceVariableWriteNode).map(&:name).uniq.each do |field|
        next unless storage[[owner,:instance,field]].empty?
        next if ns.first["defined_methods"].any? { _1["name"] == "#{field.to_s.delete_prefix('@')}=" }
        sites = origins(ctor,local,field)
        next unless sites
        fields[[owner,:ivar,field]] = "(::Integer)?"
        evidence << {owner:,field:,sites:,sources:local.map { _1.values_at(:path,:sha) }.uniq,initial:"nil",
          requires:"ordinary nil/String/Integer scalar conversion or exception, no hidden writers"}
      end
    end
    [fields,evidence]
  end

  def expression(n,owner,path,positions,readers,local)
    return :integer if Prism::IntegerNode === n
    if Prism::ParenthesesNode === n && Prism::StatementsNode === n.body && n.body.body.one?
      return expression(n.body.body.first,owner,path,positions,readers,local)
    end
    return unless Prism::CallNode === n && !n.block && !n.safe_navigation?
    if !n.receiver && !n.arguments
      return unless ArrayReader.reached?(positions,path,n,"#{owner}##{n.name}")
      return :optional if readers.include?(n.name)
      candidate = local.find { _1[:key].last == n.name }
      return :integer if candidate && candidate[:types] == ["::Integer"]
    elsif [:+,:-,:*].include?(n.name) && n.arguments&.arguments&.one?
      lhs,rhs = [n.receiver,n.arguments.arguments.first].map { expression(_1,owner,path,positions,readers,local) }
      return :normal if lhs && rhs && [lhs,rhs].any? { _1 != :integer }
      return :integer if lhs && rhs
    end
    nil
  end

  def normal(rows,positions,fields,witnesses)
    updates = {}
    proof = []
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && row[:types] == ["untyped"]
      body = row[:node].body
      next unless Prism::StatementsNode === body && body.body.one?
      readers = witnesses.filter_map do |w|
        w[:reader] if w[:owner] == owner && fields[[owner,:ivar,w[:field]]] == "(::Integer)?"
      end
      next if readers.empty?
      local = rows.select { _1[:key].take(2) == [owner,:instance] }
      next unless expression(body.body.first,owner,row[:path],positions,readers,local) == :normal
      updates[[owner,:return,name]] = "::Integer"
      proof << {owner:,name:,readers:,source:row[:sha],expr:row[:body],
        requires:"standard Integer arithmetic; nil operand raises, no rescue inside expression"}
    end
    [updates,proof]
  end
end
