# frozen_string_literal: true
require_relative "spine_exits"

module MemoDiscriminator
  module_function

  def writes(nodes,name)
    nodes.select do |n|
      n.type.to_s.start_with?("instance_variable_") && !(Prism::InstanceVariableReadNode === n) && n.name == name
    end
  end

  def allocation(source,client,branch,reader,holder)
    cls = Prism.parse(source).value.statements.body.first
    return unless Prism::ClassNode === cls && Prism::ConstantReadNode === cls.constant_path
    app = SpineExits.subtree(cls)
    callers = SpineExits.subtree(Prism.parse(client).value)
    contexts = callers.grep(Prism::DefNode).select do |n|
      n.location.start_offset <= branch.location.start_offset && n.location.end_offset >= branch.location.end_offset
    end
    return unless contexts.one? && !contexts.first.receiver && Prism::StatementsNode === contexts.first.body
    region = SpineExits.subtree(contexts.first.body)
    bound = writes(region,holder)
    return unless bound.one? && Prism::InstanceVariableWriteNode === bound.first &&
      contexts.first.body.body.include?(bound.first) && bound.first.location.end_offset < branch.location.start_offset
    make = bound.first.value
    return unless RelationSpine.ordinary?(make) && make.name == :new && Prism::ConstantReadNode === make.receiver &&
      make.receiver.name == cls.constant_path.name
    return if region.grep(Prism::InstanceVariableReadNode).any? do |n|
      n.name == holder && n.location.start_offset < bound.first.location.end_offset
    end
    return if (app+region).grep(Prism::CallNode).any? do |c|
      %i[instance_variable_set remove_instance_variable instance_eval class_eval eval define_method initialize
         attr_accessor attr_writer send public_send __send__].include?(c.name)
    end
    members = cls.body.body
    names = members.grep(Prism::DefNode)
    return if names.any? { |fn| fn.name == reader || fn.name == :new }
    declarations = members.grep(Prism::CallNode).select do |call|
      call.name == :attr_reader && !call.receiver && !call.block &&
        call.arguments&.arguments&.any? { |arg| Prism::SymbolNode === arg && arg.unescaped == reader.to_s }
    end
    return unless declarations.one?
    init = names.select { |fn| !fn.receiver && fn.name == :initialize }
    return unless init.one? && Prism::StatementsNode === init.first.body
    writes = writes(app,:"@#{reader}")
    return unless writes.one? && Prism::InstanceVariableWriteNode === writes.first &&
      init.first.body.body.include?(writes.first)
    {caller:contexts.first.name,holder:,site:make.message_loc.start_offset,owner:cls.constant_path.name,
     declaration:declarations.first.location.start_offset,write:writes.first.location.start_offset,
     requires:"standard construction, no callback or external rebinding, stable scalar equality, no reflective writes"}
  end
end
