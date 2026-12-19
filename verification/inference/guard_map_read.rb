# frozen_string_literal: true
require "prism"
module GuardMapRead
  module_function
  def one(fn)
    fn.body.body.first if Prism::StatementsNode === fn.body && fn.body.body.one?
  end

  def inspect_path(src,selector,keyword,pairs)
    tree = Prism.parse(src)
    return unless tree.success? && pairs.map(&:first).uniq.size == pairs.size
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice
    defs = mod.body.body.grep(Prism::DefNode).reject(&:receiver)
    return unless defs.map(&:name).uniq.size == defs.size
    caller = defs.find { _1.name.to_s==selector }
    return unless caller && Prism::IfNode === (branch=one(caller))
    path = []
    call = branch.predicate
    local = keyword
    2.times do |i|
      return unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one?
      arg = call.arguments.arguments.first
      return unless Prism::LocalVariableReadNode === arg && arg.name.to_s == local
      site = [call.location.start_offset,call.location.end_offset,call.name.to_s]
      _,a,b = pairs.find { _1.first == site }
      return unless [a,b].all? { |r| r && r["kind"]=="typed" && r["method_decls"]==["::#{owner}##{call.name}"] }
      target = defs.find { _1.name == call.name }
      param = target&.parameters&.requireds&.first
      return unless Prism::RequiredParameterNode === param && target.parameters.compact_child_nodes == [param]
      local = param.name.to_s
      path << {dispatch:[owner,"instance",call.name.to_s],site:,param:local}
      expr = one(target)
      if i.zero?
        return unless Prism::AndNode === expr && Prism::CallNode === expr.right && !expr.right.receiver && !expr.right.arguments && !expr.right.block
        call = expr.left
        next
      end
      return unless Prism::CallNode === expr && expr.name == :present? && !expr.arguments && !expr.block && !expr.safe_navigation?
      sel = expr.receiver
      return unless Prism::CallNode === sel && sel.name==:select && !sel.arguments && !sel.safe_navigation? &&
        Prism::LocalVariableReadNode === sel.receiver && sel.receiver.name.to_s == local && Prism::BlockNode === sel.block
      ps = sel.block.parameters
      return unless Prism::BlockParametersNode === ps && ps.locals.empty? && ps.parameters
      args = ps.parameters.requireds
      return unless args.size == 2 && args == ps.parameters.compact_child_nodes && args.all? { Prism::RequiredParameterNode === _1 }
      k,v = args.map { _1.name.to_s }
      return unless [k,v,local].uniq.size==3
      comparison = one(sel.block)
      return unless Prism::CallNode === comparison && comparison.name==:!= && comparison.arguments&.arguments&.one?
      lookup = comparison.receiver
      return unless Prism::CallNode === lookup && lookup.name==:[] && Prism::CallNode === lookup.receiver
      attrs = lookup.receiver
      return unless attrs.name==:attributes && Prism::CallNode === attrs.receiver && !attrs.receiver.receiver
      return unless comparison.slice=="#{attrs.receiver.name}.attributes[#{k}.to_s] != #{v}"
      path.last[:block] = [sel.block.location.start_offset,k,v]
    end
    path
  end
end
