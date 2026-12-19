# frozen_string_literal: true
require_relative "write_template"
require_relative "write_effect"

module ViewDefault
  module_function

  def plain(n,name)
    Prism::CallNode === n && n.name == name && !n.safe_navigation? && !n.block
  end

  def field_writes(root,key)
    WriteEffect.nodes(root).select do |n|
      n.type.to_s.start_with?("instance_variable_") && n.name == key && !(Prism::InstanceVariableReadNode === n)
    end
  end

  def fallback(klass,reader)
    members = klass.body.body
    attrs = members.select { plain(_1,:attr_reader) && !_1.receiver }
    return unless attrs.one? { |a| a.arguments&.arguments.to_a.any? { Prism::SymbolNode === _1 && _1.unescaped == reader.to_s } }
    defs = members.grep(Prism::DefNode).reject(&:receiver)
    return if defs.any? { _1.name == reader }
    inits = defs.select { _1.name == :initialize }
    return unless inits.one? && Prism::StatementsNode === inits.first.body
    init = inits.first
    param = init.parameters&.requireds&.first
    return unless Prism::RequiredParameterNode === param && init.parameters.compact_child_nodes == init.parameters.requireds
    writes = field_writes(klass,:"@#{reader}")
    return unless writes.one? && Prism::InstanceVariableWriteNode === writes.first && init.body.body.include?(writes.first)
    cond = writes.first.value
    return unless Prism::IfNode === cond && Prism::ElseNode === cond.subsequent
    test = cond.predicate
    return unless plain(test,:include?) && test.arguments&.arguments&.one? && Prism::ArrayNode === test.receiver &&
      test.receiver.elements.all? { Prism::StringNode === _1 }
    lookup = test.arguments.arguments.first
    return unless plain(lookup,:[]) && Prism::LocalVariableReadNode === lookup.receiver &&
      lookup.receiver.name == param.name && lookup.arguments&.arguments&.one?
    key = lookup.arguments.arguments.first
    arm = cond.subsequent.statements
    return unless Prism::SymbolNode === key && arm&.body&.one? && Prism::SymbolNode === arm.body.first
    return if WriteEffect.nodes(init).any? { _1.respond_to?(:name) && _1.name == param.name && _1.type.to_s.start_with?("local_variable_") && !(Prism::LocalVariableReadNode === _1) }
    {key:key.unescaped,value:arm.body.first.unescaped,assignment:writes.first.location.start_offset,
     arity:init.parameters.requireds.size}
  end

  def guard(n,holder,reader)
    return unless Prism::IfNode === n
    test = n.predicate
    return unless plain(test,:==) && test.arguments&.arguments&.one? && plain(test.receiver,reader) &&
      !test.receiver.arguments && Prism::InstanceVariableReadNode === test.receiver.receiver &&
      test.receiver.receiver.name == holder
    arg = test.arguments.arguments.first
    arg.unescaped if Prism::SymbolNode === arg
  end

  def derive(source,client,view,action:,holder:,field:,reader:,template:)
    app,controller = [source,client].map do |text|
      ast = Prism.parse(text)
      return unless ast.success? && ast.value.statements.body.one?
      cls = ast.value.statements.body.first
      return unless Prism::ClassNode === cls && cls.body
      cls
    end
    default = fallback(app,reader) or return
    methods = controller.body.body.grep(Prism::DefNode).reject(&:receiver).select { _1.name == action }
    return unless methods.one? && Prism::StatementsNode === methods.first.body
    setup,assign,render = methods.first.body.body.last(3)
    return unless Prism::InstanceVariableWriteNode === setup && setup.name == holder &&
      Prism::InstanceVariableWriteNode === assign && assign.name == field &&
      Prism::ArrayNode === assign.value && assign.value.elements.empty?
    make = setup.value
    return unless plain(make,:new) && Prism::ConstantReadNode === make.receiver &&
      make.receiver.slice == app.constant_path.slice && make.arguments&.arguments&.size == default[:arity]
    hash,*rest = make.arguments.arguments
    return unless Prism::HashNode === hash && rest.all? { Prism::NilNode === _1 }
    return unless hash.elements.all? do |pair|
      Prism::AssocNode === pair && Prism::SymbolNode === pair.key && pair.key.unescaped != default[:key] &&
        [Prism::IntegerNode,Prism::NilNode,Prism::StringNode].include?(pair.value.class)
    end
    return unless plain(render,:render) && !render.receiver && render.arguments&.arguments&.one? &&
      Prism::SymbolNode === render.arguments.arguments.first && render.arguments.arguments.first.unescaped == template.to_s
    tree = WriteTemplate.syntax(view) or return
    return unless field_writes(tree,holder).empty? && field_writes(tree,field).empty?
    nodes = WriteEffect.nodes(tree)
    reads = nodes.grep(Prism::InstanceVariableReadNode).select { _1.name == field }
    return unless reads.size == 2
    branches = nodes.grep(Prism::IfNode).select do |node|
      first = guard(node,holder,reader)
      first && first != default[:value] && guard(node.subsequent,holder,reader) == default[:value]
    end
    return unless branches.one?
    branch = branches.first
    skipped = WriteEffect.nodes(branch.statements) & reads
    live = WriteEffect.nodes(branch.subsequent.statements) & reads
    return unless skipped.one? && live.one?
    iteration = nodes.grep(Prism::CallNode).find { _1.receiver.equal?(live.first) }
    return unless plain_iteration?(iteration)
    {status: :conditional,action:,default:,empty:assign.location.start_offset,
      skipped:skipped.first.location.start_line-1,zero_yield:live.first.location.start_line-1,
      hashes:[source,client,view].map { Digest::SHA256.hexdigest(_1) },
      requires:"exact render and reader, ordinary Hash, Array, symbol equality, no alias writes, overrides or callbacks changing holder or field"}
  end

  def plain_iteration?(node)
    Prism::CallNode === node && node.name == :each && !node.safe_navigation? && !node.arguments && Prism::BlockNode === node.block
  end
end
