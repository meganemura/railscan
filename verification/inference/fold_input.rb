# frozen_string_literal: true
require_relative "fold_storage"

module FoldInput
  module_function

  # Sufficient protocol for the operation, not an observed caller type.
  def contract(source)
    decl = RBS::Parser.parse_signature(source).last.select { _1.name.to_s == "Hash" }
    return unless decl.one?
    members = decl.first.members
    keys = members.grep(RBS::AST::Declarations::Interface).select { _1.name.to_s == "_Key" }
    return unless keys.one? && keys.first.members.map(&:name) == [:hash,:eql?]
    methods = members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind == :instance && _1.name == :[] }
    return unless methods.one? && methods.first.overloads.one?
    signature = methods.first.overloads.first.method_type
    return unless signature.to_s == "(_Key key) -> V"
    {input:"::Hash::_Key",api:signature.to_s,sha:Digest::SHA256.hexdigest(source),version:RBS::VERSION}
  end

  def derive(proof,reader,contract)
    return unless contract
    evidence = FoldStorage.lookup(proof,reader) || FoldStorage.project(proof,reader)
    return unless evidence
    signature = "def #{reader.name}: (#{contract.fetch(:input)}) -> #{evidence.fetch(:result)}"
    RBS::Parser.parse_signature("class Example\n  #{signature}\nend")
    {signature:,contract:,evidence:,verified:false,requires:"caller satisfies core protocol; no other uses of key"}
  end
end

module FoldInput
  module_function

  def unary(node)
    params = node.parameters&.compact_child_nodes
    params.first.name if params&.one? && Prism::RequiredParameterNode === params.first
  end

  def predicate?(node,param,name)
    CountRegion.ordinary?(node) && !node.arguments && node.name == name && RecordFold.local?(node.receiver,param)
  end

  def forwarded(proof,method,init,source)
    return unless proof && proof[:source] == [init,method].map { Digest::SHA256.hexdigest(_1.slice) }
    input = unary(method) or return
    outer = unary(init) or return
    return unless method.body.body.size == 3 && init.body.body.one?
    guard,bind,_ = method.body.body
    return unless predicate?(guard.predicate,input,:empty?)
    args = bind.value.receiver.arguments.arguments.first.elements
    return unless args.one? && Prism::AssocNode === args.first && Prism::SymbolNode === args.first.key
    return unless RecordFold.local?(args.first.value,input)
    branch = init.body.body.first
    return unless predicate?(branch.predicate,outer,:nil?) && branch.subsequent.statements.body.one?
    passed = branch.subsequent.statements.body.first.value.arguments&.arguments
    return unless passed&.one? && RecordFold.local?(passed.first,outer)
    owner = "::#{proof[:term][:model]}"
    decls = RBS::Parser.parse_signature(source).last.select { _1.name.to_s == owner }
    return unless decls.one?
    where = decls.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == :where && _1.kind == :singleton }
    return unless where.one?
    key = args.first.key.unescaped.to_sym
    signatures = where.first.overloads.map(&:method_type).select do |sig|
      fn = sig.type
      fn.optional_keywords.key?(key) && fn.required_keywords.empty? && fn.required_positionals.empty? &&
        fn.trailing_positionals.empty? && !sig.block && sig.type_params.empty?
    end
    return unless signatures.one?
    type = signatures.first.type.optional_keywords.fetch(key).type
    return if type.to_s.match?(/\b(untyped|top|bot|void)\b/)
    bound = "((#{type}) & ::_FoldEmpty)"
    api = "interface _FoldEmpty\n  def empty?: () -> bool\nend"
    RBS::Parser.parse_signature(api)
    [bound,"#{bound}?"].each { RBS::Parser.parse_type(_1) }
    {factory:bound,constructor:"#{bound}?",api:,key:,where:signatures.first.to_s,
      sha:Digest::SHA256.hexdigest(source),requires:"standard nil?, empty? and where keyword semantics; sufficient domain only"}
  end
end
