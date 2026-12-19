# frozen_string_literal: true
# Join an observed alias to a single expression inside a generated method.
require "prism"
require "digest"
require "json"
require "rbs"
module OperatorGateway
  module_function

  def infer(source, host, caller_name, lookup, signatures)
    parsed = Prism.parse(source)
    return unless parsed.success?
    top = parsed.value.statements.body
    classes = top.grep(Prism::ClassNode).select { _1.constant_path.slice == host }
    return unless classes.one?
    body = classes.first.body.body
    definitions = body.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
    group = definitions[caller_name]
    return unless group&.one? && group.first.body.body.one?
    send = group.first.body.body.first
    return unless Prism::CallNode === send && Prism::SelfNode === send.receiver && !send.safe_navigation? &&
      !send.block && send.arguments&.arguments&.one? && Prism::StringNode === send.arguments.arguments.first
    selector = send.name
    binding = lookup.fetch(selector)
    name,line,arity = binding
    return unless name != selector && arity == 1 && lookup[name] == binding
    loops = body.grep(Prism::CallNode).select { _1.name == :each && Prism::BlockNode === _1.block }
    generators = loops.flat_map { _1.block.body.body.grep(Prism::CallNode) }.select do |node|
      node.name == :define_method && !node.receiver && Prism::BlockNode === node.block &&
        node.block.location.start_line == line
    end
    return unless generators.one?
    block = generators.first.block
    return unless Prism::StatementsNode === block.body && block.body.body.one?
    link = block.body.body.first
    return unless Prism::CallNode === link && !link.receiver && !link.block && link.arguments &&
      link.arguments.arguments.all? { Prism::LocalVariableReadNode === _1 }
    helpers = definitions[link.name]
    return unless helpers&.one?
    helper = helpers.first
    count = link.arguments.arguments.size
    return unless lookup[link.name] == [link.name,helper.location.start_line,count]
    result = signatures.fetch(link.name.to_s)
    return unless result&.match?(/\A(?:::[A-Z]\w*)+\z/)
    {host:,caller:caller_name,selector:,name:,line:,helper:link.name,result:,source:Digest::SHA256.hexdigest(source),
      lookup:,depends:"Single loaded host, exact source, stable aliases and helper, ordinary argument binding, no later overrides"}
  end
end
