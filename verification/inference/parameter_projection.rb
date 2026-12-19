# frozen_string_literal: true
require "digest"
require_relative "call_shape"

module ParameterProjection
  module_function

  def derive(fn,plans={})
    shape = CallShape.shape(fn)
    return unless shape && fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    value = fn.body.body.first
    return choice(fn,shape,value) if Prism::IfNode === value
    if Prism::CallNode === value && !value.receiver && (parent = plans[value.name])
      return if parent[:extra]
      call = value
      return if call.breadth_first_search do |n|
        !%i[call_node arguments_node keyword_hash_node assoc_node symbol_node local_variable_read_node
          integer_node string_node nil_node true_node false_node self_node].include?(n.type) ||
          (Prism::CallNode === n && !n.equal?(call))
      end
      if parent[:arms]
        test = argument(parent.merge(slot:parent[:condition]),call)
        return unless Prism::LocalVariableReadNode === test
        selections = parent[:arms].map { |slot| argument(parent.merge(slot:slot),call) }
        variables = selections.grep(Prism::LocalVariableReadNode)
        return unless variables.one?
        value = variables.first
        other = (selections - variables).first
        extra = case other
        when Prism::StringNode then "::String"
        when Prism::IntegerNode then "::Integer"
        when Prism::NilNode then "nil"
        else return
        end
      else
        value = argument(parent,call)
      end
    end
    return unless Prism::LocalVariableReadNode === value && value.depth.zero?
    params = fn.parameters
    positional = params.requireds + params.optionals
    all = positional + params.keywords
    return unless all.map(&:name).uniq.size == all.size
    index = all.index { _1.name == value.name }
    return unless index
    selected = all[index]
    default = selected.value if selected.respond_to?(:value)
    return if default && !(Prism::NilNode === default)
    output = default ? "Input?" : "Input"
    output = "(#{output} | #{extra})" if extra
    slots = all.map.with_index do |arg,i|
      keyword = i >= positional.size
      prefix = arg.respond_to?(:value) ? "?" : ""
      prefix += "#{arg.name}: " if keyword
      prefix + (i == index ? "Input" : "untyped")
    end
    {extra:,slot:index < positional.size ? index : selected.name,shape:,optional:!!default,
      parent:call && [call.name,call.location.start_offset,parent[:source]],source:Digest::SHA256.hexdigest(fn.slice),
      range:[value.location.start_offset,value.location.end_offset],
      signature:"def #{fn.name}: [Input] (#{slots.join(', ')}) -> #{output}"}
  end

  def choice(fn,shape,node)
    return unless Prism::ElseNode === node.subsequent && shape[1].zero? && shape.last.empty?
    params = fn.parameters.requireds + fn.parameters.keywords
    names = params.map(&:name)
    return unless names.uniq.size == names.size
    key = lambda do |read|
      return unless Prism::LocalVariableReadNode === read && read.depth.zero?
      i = names.index(read.name)
      i && (i < shape.first ? i : read.name)
    end
    condition = key.call(node.predicate)
    return unless condition
    arms = [node.statements,node.subsequent.statements].map do |body|
      return unless body&.body&.one?
      key.call(body.body.first)
    end
    return unless arms.all? && arms.uniq.size == 2
    slots = names.each_with_index.map do |name,i|
      slot = i < shape.first ? i : name
      prefix = i < shape.first ? "" : "#{name}: "
      prefix + (arms.index(slot) ? %w[Left Right][arms.index(slot)] : "untyped")
    end
    {shape:,condition:,arms:,source:Digest::SHA256.hexdigest(fn.slice),
      range:[node.location.start_offset,node.location.end_offset],
      signature:"def #{fn.name}: [Left, Right] (#{slots.join(', ')}) -> (Left | Right)"}
  end

  def argument(plan,call)

    return unless CallShape.accepts?(plan[:shape],call)
    args = call.arguments ? call.arguments.arguments.dup : []
    keys = {}
    if Prism::KeywordHashNode === args.last
      args.pop.elements.each { |pair| keys[pair.key.unescaped.to_sym] = pair.value }
    end
    slot = plan[:slot]
    Integer === slot ? args[slot] : keys[slot]
  end

  def bind(plan,call)
    return unless CallShape.accepts?(plan[:shape],call)
    if plan[:extra]
      result = bind(plan.merge(extra:nil),call)
      return result && [result,plan[:extra]].uniq
    end
    if plan[:arms]
      test = argument(plan.merge(slot:plan[:condition]),call)
      branches = case test
      when Prism::TrueNode,Prism::IntegerNode,Prism::StringNode then [0]
      when Prism::FalseNode,Prism::NilNode then [1]
      else [0,1]
      end
      types = branches.map { |i| bind({shape:plan[:shape],slot:plan[:arms][i]},call) }
      return types.all? ? types.uniq : nil
    end
    arg = argument(plan,call)
    case arg
    when Prism::NilNode then "nil"
    when Prism::IntegerNode then "::Integer"
    when Prism::StringNode then "::String"
    when nil then "nil" if plan[:optional]
    end
  end
end
