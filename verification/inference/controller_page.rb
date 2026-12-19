# frozen_string_literal: true

require_relative "controller_literals"
module ControllerPage
  module_function

  def controller?(owner,spaces)
    seen = {}
    until seen[owner]
      return true if %w[ActionController::Base ActionController::API].include?(owner)
      seen[owner] = true
      entries = spaces[owner]
      return false unless entries&.one? && entries.first["prepends"] == []
      owner = entries.first["superclass"]
    end
    false
  end

  def scalar?(node)
    return false unless Prism::CallNode === node && node.name == :to_i && !node.arguments && !node.block && !node.safe_navigation?
    key = node.receiver
    return false unless Prism::CallNode === key && key.name == :[] && !key.block && !key.safe_navigation? &&
      key.arguments&.arguments&.one? && Prism::SymbolNode === key.arguments.arguments.first
    recv = key.receiver
    Prism::CallNode === recv && recv.name == :params && !recv.receiver && !recv.arguments && !recv.block
  end

  def arithmetic?(n,field,locals)
    case n
    when Prism::InstanceVariableReadNode then n.name == field
    when Prism::IntegerNode then true
    when Prism::LocalVariableReadNode then locals.include?(n.name)
    when Prism::ParenthesesNode
      Prism::StatementsNode === n.body && n.body.body.one? && arithmetic?(n.body.body.first,field,locals)
    when Prism::CallNode
      [:+,:-,:*].include?(n.name) && !n.block && !n.safe_navigation? && n.arguments&.arguments&.one? &&
        arithmetic?(n.receiver,field,locals) && arithmetic?(n.arguments.arguments.first,field,locals)
    end
  end

  def solve(rows,spaces,storage,positions)
    updates = {}
    evidence = []
    rows.group_by { _1[:key].first }.each do |owner,local|
      name = owner.delete_prefix("::")
      next unless controller?(name,spaces) && spaces[name]&.one?
      local = local.select { _1[:key][1] == :instance }
      next unless local.map { _1[:key] }.uniq.size == local.size
      nodes = local.to_h do |m|
        list = [m[:node]]
        list.each { list.concat(_1.compact_child_nodes) }
        [m[:key].last,list]
      end
      all = nodes.values.flatten
      next if all.grep(Prism::CallNode).any? { [:instance_variable_set,:remove_instance_variable].include?(_1.name) }
      next if local.any? { _1[:key].last == :params }
      all.grep(Prism::InstanceVariableWriteNode).select { scalar?(_1.value) }.map(&:name).uniq.each do |field|
        next unless storage[[owner,:instance,field]].empty?
        next if spaces[name].first["defined_methods"].any? { _1["name"] == "#{field.to_s.delete_prefix('@')}=" }
        writes = all.select { _1.respond_to?(:name) && _1.name == field && !(Prism::InstanceVariableReadNode === _1) }
        next unless writes.all? { Prism::InstanceVariableWriteNode === _1 && (scalar?(_1.value) || Prism::IntegerNode === _1.value) }
        domain = "(::Integer)?"
        updates[[owner,:ivar,field]] = domain if ENV["PAGE_STORAGE"] == "probe"
        setters = local.filter_map do |m|
          b = m[:node].body
          m[:key].last if Prism::StatementsNode === b && writes.include?(b.body.first)
        end
        traces = []
        local.each do |m|
          meth = m[:key].last
          b = m[:node].body
          next unless m[:types] == ["untyped"] && Prism::StatementsNode === b
          expr = b.body.last
          next unless nodes[meth].grep(Prism::InstanceVariableReadNode).any? { _1.name == field }
          prefix = b.body[0...-1]
          if Prism::InstanceVariableReadNode === expr && expr.name == field
            first = prefix.first
            helper = Prism::CallNode === first && !first.receiver && !first.arguments && !first.block &&
              setters.include?(first.name) && ArrayReader.reached?(positions,m[:path],first,"#{owner}##{first.name}")
            next if nodes[meth].any? { Prism::ReturnNode === _1 }
            rule = helper ? :helper : setters.include?(meth) ? :write : :nullable
          elsif Prism::CallNode === expr && prefix.all? { Prism::LocalVariableWriteNode === _1 && Prism::IntegerNode === _1.value } &&
              arithmetic?(expr,field,prefix.map(&:name))
            rule = :normal_arithmetic
          else
            next
          end
          updates[[owner,:return,meth]] = rule == :nullable ? "(::Integer)?" : "::Integer"
          traces << [meth,rule,m[:site],expr.slice]
        end
        evidence << {owner:,field:,domain:,setters:,traces:,writes:writes.map { [_1.location.start_line,_1.slice] },
          sources:local.map { _1.values_at(:path,:sha) }.uniq,
          requires:"standard params scalar to_i or raise; ordinary Integer operations, nil arithmetic raises; all writers visible, no alias mutation or override; no callback dominance assumed"}
      end
    end
    [updates,evidence]
  end
end

class DeliveryState
  def controller_fields(positions)
    values,proof = ControllerPage.solve(rows,@spaces,@storage,positions)
    if ENV["CONTROLLER_LITERALS"] == "1" || ENV["TUPLE_COLUMNS"] == "1"
      more,sites = ControllerLiterals.solve(rows,@spaces,@storage,positions)
      values.merge!(more)
      proof.concat(sites)
    end
    [values,proof]
  end
end
