# frozen_string_literal: true
require_relative "normal_arithmetic"
module NumericBoundary
  module_function

  # A structural requirement on the input is not evidence of caller
  # conformance. A closed family needs a witness for every entry.
  def integer_reset?(first,fallback)
    return unless Prism::IfNode === fallback && !fallback.subsequent && fallback.statements&.body&.one?
    replace = fallback.statements.body.first
    return unless Prism::InstanceVariableWriteNode === replace && replace.name == first.name &&
      Prism::IntegerNode === replace.value
    guard = fallback.predicate
    return unless Prism::CallNode === guard && !guard.block && !guard.safe_navigation? && guard.name == :== &&
      Prism::InstanceVariableReadNode === guard.receiver && guard.receiver.name == first.name &&
      guard.arguments&.arguments&.one? && Prism::IntegerNode === guard.arguments.arguments.first
    true
  end

  def conversions(boot,env,entries)
    return if entries.empty?
    protocol = env.interface_decls.fetch(RBS::TypeName.parse("::_ToI")).decl
    return unless protocol.members.one? && protocol.members.first.name == :to_i &&
      protocol.members.first.overloads.map { _1.method_type.to_s } == ["() -> ::Integer"]
    builder = RBS::DefinitionBuilder.new(env:)
    proofs = entries.map do |key,hit|
      return unless hit[:boot] == boot && hit[:exact] && hit[:standard] && hit[:id]
      klass = hit.fetch(:type)
      return unless %w[::String ::Integer ::NilClass ::Float].include?(klass)
      decls = FormatProof.read(builder,klass,:to_i)
      return unless decls.one? && decls.first[:declared] == klass
      sig = RBS::Parser.parse_method_type(decls.first[:signature])
      return unless sig.type.required_positionals.empty? && sig.type.required_keywords.empty? && !sig.block
      result = sig.type.return_type.to_s
      return unless result == "::Integer" || (klass == "::Integer" && result == "self") ||
        (klass == "::NilClass" && result == "0")
      {key:,hit:,decls:}
    end
    [protocol,proofs]
  rescue RBS::BaseError, KeyError
    nil
  end

  def derive(source,boot,env,entries,expected,closed:)
    return unless closed && boot && expected.any? && expected.uniq == expected && expected.sort == entries.keys.sort
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?
    cls = tree.value.statements.body.first
    return unless Prism::ClassNode === cls && Prism::StatementsNode === cls.body
    ctors = cls.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name == :initialize }
    return unless ctors.one?
    ctor = ctors.first
    return unless ctor.parameters&.compact_child_nodes&.one? && Prism::RequiredParameterNode === ctor.parameters.requireds.first
    arg = ctor.parameters.requireds.first
    return unless Prism::StatementsNode === ctor.body && ctor.body.body.size == 2
    first,fallback = ctor.body.body
    return unless Prism::InstanceVariableWriteNode === first
    conv = first.value
    return unless Prism::CallNode === conv && conv.name == :to_i && !conv.safe_navigation? && !conv.arguments &&
      !conv.block && Prism::LocalVariableReadNode === conv.receiver && conv.receiver.name == arg.name
    return unless integer_reset?(first,fallback)
    protocol,proofs = conversions(boot,env,entries)
    return unless proofs
    {status: :conditional,boot:,source:Digest::SHA256.hexdigest(source),field:first.name,param:arg.name,
     offset:conv.location.start_offset,contract:"::_ToI",protocol:Digest::SHA256.hexdigest(protocol.location.buffer.content),
     proofs:,storage:"::Integer?",premise:"all constructor entries and field writes, ordinary conversion or exception, cold nil allowed"}
  rescue RBS::BaseError, KeyError
    nil
  end
end
