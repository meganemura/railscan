# frozen_string_literal: true
require_relative "setter_tail"

module SetterInput
  module_function

  def derive(fn,core)
    args = fn.parameters&.compact_child_nodes
    return unless !fn.receiver && fn.name.to_s.end_with?("=") && args&.one? && Prism::RequiredParameterNode === args.first
    return unless Prism::StatementsNode === fn.body && fn.body.body.size == 2
    write,tail = fn.body.body
    return unless Prism::CallNode === write && write.name == :[]= && write.attribute_write? && Prism::SelfNode === write.receiver
    return unless write.arguments&.arguments&.size == 2 && !write.block
    field,trim = write.arguments.arguments
    return unless Prism::SymbolNode === field && "#{field.unescaped}=" == fn.name.to_s
    return unless plain?(trim,:rstrip) && plain?(trim.receiver,:to_s)
    input = trim.receiver.receiver
    return unless Prism::LocalVariableReadNode === input && input.name == args.first.name
    return unless Prism::CallNode === tail && tail.attribute_write? && Prism::SelfNode === tail.receiver && !tail.block
    return unless tail.arguments&.arguments&.one?
    rhs = tail.arguments.arguments.first
    return unless Prism::CallNode === rhs && !rhs.receiver && !rhs.arguments && !rhs.block
    decls = RBS::Parser.parse_signature(core).last.grep(RBS::AST::Declarations::Interface).select { _1.name.to_s == "_ToS" }
    return unless decls.one? && decls.first.members.one?
    method = decls.first.members.first
    return unless method.name == :to_s && method.overloads.map { _1.method_type.to_s } == ["() -> String"]
    {arg:input.name,type:"::_ToS",parameter:"[Input < ::_ToS] (Input)",site:input.location.start_offset,field:field.unescaped,
      source:Digest::SHA256.hexdigest(fn.slice),core:Digest::SHA256.hexdigest(core),verified:false,
      requires:"sufficient input protocol, ordinary String#rstrip, no reflective input access; caller conformance unverified"}
  end

  def plain?(node,name)
    Prism::CallNode === node && node.name == name && !node.arguments && !node.safe_navigation? && !node.block
  end
end
