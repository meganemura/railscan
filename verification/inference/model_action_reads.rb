# frozen_string_literal: true
require_relative "model_writes"

module ModelActionReads
  module_function

  def applicable?(registration,callback,action)
    return unless registration.name == :before_action && !registration.receiver && !registration.block
    args = registration.arguments&.arguments or return
    return unless Prism::SymbolNode === args.first && args.first.unescaped == callback.to_s
    return true if args.one?
    return unless args.size == 2 && Prism::KeywordHashNode === args.last && args.last.elements.one?
    opt = args.last.elements.first
    return unless Prism::AssocNode === opt && Prism::SymbolNode === opt.key && opt.key.unescaped == "only"
    names = Prism::ArrayNode === opt.value ? opt.value.elements : [opt.value]
    names.all? { Prism::SymbolNode === _1 } && names.any? { _1.unescaped == action.to_s }
  end

  def solve(rows,writes,prefix:false)
    out = []
    writes.each do |proof|
      owner,kind,callback = proof[:key]
      next unless kind == :instance && proof[:path].include?("/app/controllers/")
      src = File.read(proof[:path])
      next unless Digest::SHA256.hexdigest(src) == proof[:digest]
      classes = Prism.parse(src).value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == owner }
      next unless classes.one?
      body = classes.first.body.body
      hooks = body.grep(Prism::CallNode)
      next if hooks.any? { %i[skip_before_action skip_action_callback skip_callback].include?(_1.name) }
      writer = rows.fetch(proof[:key])
      next unless writer[:fn].body.body.one? || (prefix && writer[:fn].body.body.last.location.start_offset == proof[:offset] &&
        !writer[:fn].breadth_first_search { |n| Prism::ReturnNode === n })
      body.grep(Prism::DefNode).each do |action|
        next if action.receiver || action.name == callback
        hook = hooks.select { applicable?(_1,callback,action.name) }
        next unless hook.one?
        nodes = [action]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        next if nodes.any? { |n| n.type.to_s.start_with?("instance_variable_") &&
          n.name == proof[:field] && !(Prism::InstanceVariableReadNode === n) }
        next if nodes.grep(Prism::CallNode).any? { %i[instance_variable_set remove_instance_variable eval].include?(_1.name) }
        nodes.grep(Prism::InstanceVariableReadNode).each do |read|
          next unless read.name == proof[:field]
          out << {write:proof,hook:hook.first.location.start_offset,action:action.name,
            read:read.location.start_offset,types:proof[:types],verified:false,
            assumes:["only on action dispatch after mandatory callback completion",
              "same receiver through read; intervening hooks, calls and block execution preserve field"]}
        end
      end
    end
    out
  end
end
