# frozen_string_literal: true
require_relative "normal_field"

module NormalCallback
  module_function

  # Specialize reads only for a callback-mediated entry on the same
  # object. Keep the direct-entry field summary unchanged.
  def project(source,proof,edge)
    return unless proof && proof[:field] && proof[:source] == Digest::SHA256.hexdigest(source)
    return unless edge[:digest] == proof[:source] && edge[:dependencies]&.any?
    return unless %i[same_receiver mandatory complete preserves].all? { edge[_1] == true }
    owner = Prism.parse(source).value.statements.body.first
    return unless owner.constant_path.slice == edge[:owner]
    body = owner.body.body
    methods = body.grep(Prism::DefNode).reject(&:receiver).to_h { |m| [m.name,m] }
    writer = methods[edge[:before]] or return
    consumer = methods[edge[:entry]] or return
    return unless writer != consumer && writer.body && consumer.body
    return unless Digest::SHA256.hexdigest(writer.slice) == proof[:digest]
    hooks = body.grep(Prism::CallNode).select { _1.name == edge[:macro] }
    return unless hooks.one?
    hook = hooks.first
    return if hook.receiver || hook.block || !hook.arguments&.arguments&.one?
    arg = hook.arguments.arguments.first
    return unless Prism::SymbolNode === arg && arg.unescaped == writer.name.to_s
    return if owner.breadth_first_search do |node|
      Prism::CallNode === node && %i[set_callback skip_callback reset_callbacks remove_instance_variable
        instance_variable_set class_eval define_method].include?(node.name)
    end
    # NormalInputs requires two adjacent leading statements. A return
    # inside a predicate or yielded block can bypass the field write.
    return if writer.parameters || writer.body.body.take(2).any? do |stmt|
      stmt.breadth_first_search { |n| %i[return_node yield_node super_node forwarding_super_node].include?(n.type) }
    end
    nodes = [consumer.body]
    nodes.each do |n|
      next if %i[class_node module_node def_node block_node lambda_node singleton_class_node].include?(n.type)
      nodes.concat(n.compact_child_nodes)
    end
    positions = nodes.grep(Prism::InstanceVariableReadNode).select { _1.name == proof[:name] }.map { _1.location.start_offset }
    return unless positions.any? && positions.all? { proof[:reads].key?(_1) }
    {edge:,hook:hook.location.start_offset,field_proof:proof,verified:false,
      via_callback:positions.to_h { [_1,proof[:normal]] },direct:proof[:reads].slice(*positions)}
  end
end
