# frozen_string_literal: true
require "prism"

# Local refinement only. Never change the generated nullable reader globally.
module FreshDelegate
  module_function

  def derive(fn,projection,sources,models)
    return unless projection && projection[:contracts].size == 2
    (owner,_,factory),(child,_,reader) = projection[:contracts].map { _1[:key] }
    target = projection[:result].delete_suffix("?").delete_prefix("::")
    return unless projection[:result].end_with?("?") && target.match?(/\A[A-Z][a-z]+\z/) && target.downcase == reader
    call = fn.body.body.first
    return if call.arguments
    args = call.receiver.arguments&.arguments
    return unless args&.size == 2
    ctor,opts = args
    return unless Prism::CallNode === ctor && ctor.name == :new && !ctor.block && !ctor.safe_navigation? &&
      Prism::ConstantReadNode === ctor.receiver && ctor.receiver.name.to_s == target
    return unless Prism::KeywordHashNode === opts && opts.elements.all? { |e| Prism::AssocNode === e && Prism::SymbolNode === e.key }
    parent,record,instance = [owner,child,target].map do |name|
      matches = models.select { _1["name"] == name }
      return unless matches.one?
      matches.first
    end
    defs = sources.fetch(parent["path"],[]).grep(Prism::DefNode).select { _1.name.to_s == factory }
    return unless defs.one?
    method = defs.first
    return unless !method.receiver && method.parameters&.requireds&.size == 2 &&
      method.parameters.requireds.all? { Prism::RequiredParameterNode === _1 } &&
      method.parameters.compact_child_nodes.size == 2 && Prism::StatementsNode === method.body && method.body.body.one?
    value,attrs = method.parameters.requireds.map(&:name)
    create = method.body.body.first
    return unless Prism::CallNode === create && create.name == :create! && !create.block && !create.safe_navigation? &&
      Prism::CallNode === create.receiver && !create.receiver.receiver && !create.receiver.arguments && !create.receiver.block
    collection = parent["associations"].select { |a| a["name"] == create.receiver.name.to_s && a["macro"] == "has_many" &&
      a["model"] == child && !a["held"] && !a["scoped"] && a["extensions"] == [] }
    return unless collection.one? && create.arguments&.arguments&.one?
    merge = create.arguments.arguments.first
    return unless Prism::CallNode === merge && !merge.block && !merge.safe_navigation? && merge.name == :merge &&
      Prism::LocalVariableReadNode === merge.receiver && merge.receiver.name == attrs && merge.arguments&.arguments&.one?
    hash = merge.arguments.arguments.first
    return unless Prism::KeywordHashNode === hash && hash.elements.one?
    pair = hash.elements.first
    return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key &&
      Prism::LocalVariableReadNode === pair.value && pair.value.name == value
    field = pair.key.unescaped
    return if opts.elements.any? { _1.key.unescaped.start_with?(field) }
    assoc = record["associations"].select { |a| a["name"] == field && a["macro"] == "belongs_to" && !a["held"] && !a["model"] }
    return unless assoc.one?
    declarations = sources.fetch(record["path"],[]).grep(Prism::CallNode).select { |n| n.name == :delegated_type &&
      !n.receiver && n.arguments&.arguments&.first&.slice == ":#{field}" }
    return unless declarations.one?
    options = declarations.first.arguments.arguments.last
    return unless Prism::KeywordHashNode === options
    types = options.elements.select { |e| Prism::AssocNode === e && e.key.slice == "types:" }
    return unless types.one?
    ref = types.first.value
    return unless Prism::ConstantPathNode === ref && Prism::ConstantReadNode === ref.parent
    spaces = sources.values.flatten(1).grep(Prism::ModuleNode).select { _1.constant_path.slice == ref.parent.slice }
    return unless spaces.one? && Prism::StatementsNode === spaces.first.body
    assignments = spaces.first.body.body.grep(Prism::ConstantWriteNode).select { _1.name == ref.name }
    return unless assignments.one?
    list = assignments.first.value
    return unless Prism::ArrayNode === list && list.elements.all? { Prism::StringNode === _1 }
    members = list.elements.map(&:unescaped)
    return unless members.include?(target)
    {members:,type_ref:ref.slice,target:instance["name"],field:,collection:collection.first,association:assoc.first,
      factory:method.slice,declaration:declarations.first.slice,
      assumes:"standard delegated_type reader for declared target, lexical model constructor, ordinary Hash merge, successful collection.create! preserves assigned tag and target through all callbacks, no reassignment/reload or override"}
  end
end
