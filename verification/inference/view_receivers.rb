# frozen_string_literal: true
require_relative "view_elements"

module ViewReceivers
  module_function

  def bindings(view,proof)
    return unless Digest::SHA256.hexdigest(view) == proof.dig(:empty,:hashes,2)
    topic,each = proof[:sites]
    tree = WriteTemplate.syntax(view) or return
    candidates = WriteEffect.nodes(tree).grep(Prism::CallNode).select do |n|
      ViewDefault.plain_iteration?(n) && n.location.start_line == each.first+1
    end
    return unless candidates.one?
    block = candidates.first.block
    return unless block.parameters.parameters.requireds.first.name == each[2]
    nodes = WriteEffect.nodes(block.body)
    return if nodes.any? { _1.respond_to?(:name) && _1.name == each[2] && !(Prism::LocalVariableReadNode === _1) }
    matches = nodes.grep(Prism::CallNode).filter_map do |call|
      next unless ViewDefault.plain(call,:render) && !call.receiver && call.arguments&.arguments&.size == 2
      name,opts = call.arguments.arguments
      next unless Prism::StringNode === name && Prism::KeywordHashNode === opts &&
        opts.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
      next unless opts.elements.map { _1.key.unescaped }.uniq.size == opts.elements.size
      pair = opts.elements.select { IdentityExit.same?(_1.value,each[2]) }
      next unless pair.one?
      [call.location.start_line-1,name.unescaped,pair.first.key.unescaped,each.last]
    end
    [topic,matches.first] if matches.one?
  end

  def project(binding,text)
    line,path,local,type = binding
    args = text.lines.first[/\A<%# locals: (\(.*\)) -%>/,1] or return
    signature = Prism.parse("def partial#{args}; end")
    return unless signature.success?
    params = signature.value.statements.body.first.parameters
    return unless params && params.keywords.one? { Prism::RequiredKeywordParameterNode === _1 && _1.name.to_s == local }
    root = WriteTemplate.syntax(text,locals:params.keywords.map(&:name)) or return
    nodes = WriteEffect.nodes(root)
    return if nodes.any? do |n|
      (n.respond_to?(:name) && n.name.to_s == local && !(Prism::LocalVariableReadNode === n)) ||
        (Prism::CallNode === n && %i[binding eval local_variable_set].include?(n.name))
    end
    calls = nodes.grep(Prism::CallNode)
    direct = calls.select { |n| Prism::LocalVariableReadNode === n.receiver && n.receiver.name.to_s == local }
    {line:,path:,local:,type:,sha:Digest::SHA256.hexdigest(text),scope: :one_render,
      sites:direct.map { [_1.message_loc.start_line-1,_1.name,_1.message_loc.start_offset] }.sort,
      requires:"strict local in selected partial, exact render dispatch, normal reach only, no rebinding"}
  end
end
