# frozen_string_literal: true
require_relative "union_record"

module ConstructionFamily
  module_function

  def inspect_source(source,field,proof)
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?
    cls = tree.value.statements.body.first
    return unless Prism::ClassNode === cls && !cls.superclass && Prism::ConstantReadNode === cls.constant_path
    return unless cls.body.body.all? { Prism::DefNode === _1 }
    all = [cls]
    all.each { all.concat(_1.compact_child_nodes) }
    calls = all.grep(Prism::CallNode)
    return if calls.any? { %i[send __send__ public_send eval instance_eval instance_exec initialize initialize_copy
      initialize_dup initialize_clone define_method alias_method instance_variable_set remove_instance_variable
      method public_method instance_method binding extend].include?(_1.name) }
    writes = all.select { |n| n.type.to_s.start_with?("instance_variable_") && !(Prism::InstanceVariableReadNode === n) && n.name == field }
    return unless writes.one? && Prism::InstanceVariableWriteNode === writes.first
    return unless proof[:evidence].all? { _1[:write] == writes.first.location.start_offset }
    creations = calls.select { _1.name == :new }
    return unless creations.map { _1.message_loc.start_offset }.sort == proof[:evidence].map { _1[:allocation] }.sort
    [cls,creations]
  end

  def project(source,raw,proof,report,entry)
    return unless entry[:boot] && entry[:boot] == proof[:entry][:boot] && entry[:closed] && entry[:no_escape] && report[:failed].empty?
    proposal = UnionRecord.derive(source,raw,proof,closed:true) or return
    cls,creations = inspect_source(source,proposal[:field],proof)
    return unless cls
    owner = cls.constant_path.name
    observations = []
    exact = lambda do |node,target|
      hits = report[:calls].select { _1[:name].to_s == node.name.to_s && _1[:line] == node.message_loc.start_line }
      next false unless hits.one? && hits.first[:kind].to_s == "typed" && hits.first[:reached] == [target]
      observations << [node.message_loc.start_offset,hits.first]
      true
    end
    return unless creations.all? { exact.call(_1,"::#{owner}.new") }
    text = proposal[:text].dup
    cls.body.body.each do |fn|
      next unless Prism::SelfNode === fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
      terminal = fn.body.body.first
      next unless Prism::CallNode === terminal && terminal.name == :allocate && !terminal.arguments &&
        !terminal.receiver && !terminal.block && !terminal.safe_navigation?
      next unless exact.call(terminal,"::Class#allocate")
      text.sub!(/(def self\.#{Regexp.escape(fn.name.to_s)}: .* -> )untyped$/) { $1+"::#{owner}[nil]" }
    end
    RBS::Parser.parse_signature(text)
    proposal.merge(text:,observations:,entry:,requires:proposal[:requires]+", exact Class#allocate and no construction escape")
  end
end
