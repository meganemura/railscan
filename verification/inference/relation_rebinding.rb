# frozen_string_literal: true
require_relative "spine_exits"
require_relative "count_region"
require_relative "relation_family"

module RelationRebinding
  module_function

  def derive(source,method,index,proof)
    return unless proof[:spine][:source] == Digest::SHA256.hexdigest(source)
    cls = Prism.parse(source).value.statements.body.first
    fn = cls.body.body.grep(Prism::DefNode).find { !_1.receiver && _1.name == method }
    return unless fn && Prism::StatementsNode === fn.body
    seed = fn.body.body.first
    terminal = fn.body.body.last
    return unless Prism::LocalVariableWriteNode === seed && Prism::LocalVariableReadNode === terminal && terminal.name == seed.name
    top = seed.value
    return unless RelationSpine.ordinary?(top) && !top.arguments && RelationSpine.ordinary?(top.receiver)
    root = top.receiver
    return unless Prism::ConstantReadNode === root.receiver && root.arguments&.arguments&.one?
    model = root.receiver.slice
    rel = "::#{model}::ActiveRecord_Relation"
    return unless proof[:helper].last.include?(rel)
    info = {"name"=>model,"scopes"=>index.keys.select { _1.first == model }.map(&:last)}
    nodes = SpineExits.subtree(fn.body)
    return if nodes.any? { |n| %i[def_node lambda_node ensure_node rescue_node].include?(n.type) }
    calls = [[root,1],[top,0]]
    effects = []
    nodes.each do |n|
      next unless n.type.to_s.start_with?("local_variable_") && n.name == terminal.name
      next if n.equal?(seed) || n.equal?(terminal)
      if Prism::LocalVariableWriteNode === n
        value = n.value
        return unless RelationSpine.ordinary?(value) && Prism::LocalVariableReadNode === value.receiver &&
          value.receiver.name == terminal.name && value.arguments&.arguments&.one?
        calls << [value,1]
      elsif Prism::LocalVariableReadNode === n
        use = nodes.grep(Prism::CallNode).find { _1.receiver.equal?(n) }
        return unless RelationSpine.ordinary?(use)
        next if nodes.grep(Prism::LocalVariableWriteNode).any? { _1.name == terminal.name && _1.value.equal?(use) }
        return unless %i[where! joins! dup order! limit! offset!].include?(use.name)
        effects << [use.message_loc.start_offset,use.name]
      else
        return
      end
    end
    scopes = calls.map { |call,arity| RelationFamily.scope(index,info,call.name,arity) }
    return unless scopes.all?
    exits = nodes.grep(Prism::ReturnNode).map do |node|
      return unless node.arguments&.arguments&.one?
      call = node.arguments.arguments.first
      return unless RelationSpine.ordinary?(call) && !call.receiver && call.name == proof[:helper].first &&
        call.arguments&.arguments&.one? && Prism::StringNode === call.arguments.arguments.first
      call.message_loc.start_offset
    end
    {source:proof[:spine][:source],id:method,scopes:,effects:,exits:,terminal:rel,
     values:exits.empty? ? [rel] : proof[:helper].last,requires:"same model at every reassignment, synchronous ordinary calls, no mutating extensions, standard scopes and helper dispatch"}
  end
end
