# frozen_string_literal: true
require "prism"
require "digest"
require "rbs"
require_relative "option_domain"

# Keep the public reader nullable. Only an exact new(...).reader edge
# benefits from a proof of successful initialization at that site.
module OptionPhase
  module_function

  # The value is evaluated once at the caller. A direct literal needs no
  # repeated lookup assumption on caller-defined [] implementations.
  def literal(arg,key)
    return unless Prism::HashNode === arg
    fields = {}
    arg.elements.each do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key &&
        Prism::StringNode === pair.value && !fields.key?(pair.key.unescaped)
      fields[pair.key.unescaped] = pair.value.unescaped
    end
    {value:fields[key],fields:,at:arg.location.start_offset}
  end

  def derive(source,boot,edge,inspect_field:nil)
    parsed = Prism.parse(source)
    return unless parsed.success? && parsed.value.statements.body.one? && boot &&
      edge[:boot] == boot && edge[:sha] == Digest::SHA256.hexdigest(source)
    host = parsed.value.statements.body.first
    return unless Prism::ClassNode === host && Prism::ConstantReadNode === host.constant_path &&
      host.constant_path.slice == edge[:owner] && Prism::StatementsNode === host.body
    nodes = [host]
    nodes.each do |node|
      return if Prism::CallNode === node && %i[attr_accessor attr_writer instance_variable_set
        remove_instance_variable define_method alias_method].include?(node.name)
      nodes.concat(node.compact_child_nodes)
    end
    methods = host.body.body.grep(Prism::DefNode)
    init = methods.select { !_1.receiver && _1.name == :initialize }
    return unless init.one? && Prism::StatementsNode === init.first.body
    ctor = init.first
    return if ctor.body.breadth_first_search { %i[return_node retry_node redo_node break_node next_node].include?(_1.type) }
    call = nodes.grep(Prism::CallNode).find { _1.location.start_offset == edge[:start] && _1.location.end_offset == edge[:end] }
    return unless call && !call.arguments && !call.block && !call.safe_navigation?
    factory = call.receiver
    if edge[:allocation] && Prism::LocalVariableReadNode === factory
      factory = nodes.grep(Prism::CallNode).find { _1.name == :new && _1.location.start_offset == edge[:allocation] }
    end
    return unless Prism::CallNode === factory && factory.name == :new && !factory.block &&
      !factory.safe_navigation? && factory.receiver&.slice == host.constant_path.slice
    ps = ctor.parameters
    args = factory.arguments&.arguments
    return unless ps && ps.requireds == ps.compact_child_nodes && ps.requireds.all?(Prism::RequiredParameterNode) &&
      args && args.size == ps.requireds.size && args.none? { %i[splat_node keyword_hash_node forwarding_arguments_node].include?(_1.type) }
    return unless edge[:targets] == ["Class#new","#{edge[:owner]}#initialize","#{edge[:owner]}##{call.name}"] &&
      edge[:intrinsics] == true && edge[:only_write] == true && edge[:exact] == true
    return if methods.any? { !_1.receiver && _1.name == call.name }
    readers = host.body.body.grep(Prism::CallNode).select do |n|
      n.name == :attr_reader && !n.receiver && !n.block && n.arguments&.arguments&.any? do |arg|
        Prism::SymbolNode === arg && arg.unescaped == call.name.to_s
      end
    end
    return unless readers.one? && edge[:reader] == readers.first.location.start_line
    field = :"@#{inspect_field || call.name}"
    writes = nodes.select { _1.type.to_s.start_with?("instance_variable_") && _1.type != :instance_variable_read_node && _1.name == field }
    return unless writes.one? && Prism::InstanceVariableWriteNode === writes.first && ctor.body.body.include?(writes.first)
    match = OptionDomain.match(writes.first) or return
    param,key = match.fetch(:input)
    slot = ps.requireds.index { _1.name == param } or return
    return unless edge[:stable] == [slot,key] && edge[:lookup_id] && edge[:origin]
    return if ctor.body.breadth_first_search { |n| n.type.to_s.start_with?("local_variable_") &&
      n.type != :local_variable_read_node && n.name == param }
    values = match[:values]
    exact = literal(args[slot],key) if edge[:literal_unchanged] == true && edge[:lookup_id] == "Hash#[]"
    if exact
      branch = writes.first.value
      choices = branch.predicate.receiver.elements.map(&:unescaped)
      values = [choices.include?(exact[:value]) ? exact[:value] : branch.subsequent.statements.body.first.unescaped]
    end
    result = values.map { ":#{_1}" }.join(" | ")
    RBS::Parser.parse_type(result)
    {status: :conditional,edge:,match:,exact:,result:,subject:inspect_field ? :write : (edge[:allocation] ? :allocation : :reader),argument:args[slot].slice,
     premise:"ordinary construction, complete reader dispatch, stable lookup at both reads, standard string equality and to_sym, no external mutation"}
  end
end
