# frozen_string_literal: true
require_relative "pluck_prefix"
require_relative "parameter_projection"

module ArrayContext
  module_function

  def binding_at(body,producer,range)
    shape = CallShape.shape(producer)
    return unless shape
    pair = body.body.each_cons(2).find do |_,stmt|
      Prism::MultiWriteNode === stmt && [stmt.value.location.start_offset,stmt.value.location.end_offset] == range
    end
    return unless pair
    bind,assignment = pair
    return unless Prism::LocalVariableWriteNode === bind && Prism::ArrayNode === bind.value
    call = assignment.value
    return unless Prism::CallNode === call && !call.receiver && call.name == producer.name &&
      CallShape.accepts?(shape,call)
    return if call.arguments&.breadth_first_search do |n|
      !%i[arguments_node local_variable_read_node keyword_hash_node assoc_node symbol_node].include?(n.type)
    end
    params = producer.parameters
    return unless params
    names = params.requireds + params.optionals + params.keywords
    return unless names.map(&:name).uniq.size == names.size
    positional = shape.first + shape[1]
    selected = names.each_with_index.select do |param,i|
      arg = ParameterProjection.argument({shape:,slot:i < positional ? i : param.name},call)
      Prism::LocalVariableReadNode === arg && arg.name == bind.name && arg.depth == bind.depth
    end
    return unless selected.one?
    param = selected.first.first.name
    return unless Prism::StatementsNode === producer.body
    return if producer.body.breadth_first_search do |n|
      n.respond_to?(:name) && n.name == param && !(Prism::LocalVariableReadNode === n)
    end
    [bind,param]
  end

  # Bind the exact container only on this edge. Splat elements stay unknown.
  def solve(body,producer,boot,edge,sites)
    return unless boot && edge[:boot] == boot && edge[:hold] == [] && Prism::StatementsNode === body
    sha = Digest::SHA256.hexdigest(producer.slice)
    return unless edge[:target] == [producer.name,sha] && edge[:caller] == Digest::SHA256.hexdigest(body.slice)
    return unless Array.instance_method(:count).owner.equal?(Array)
    pair = binding_at(body,producer,edge[:range])
    return unless pair
    bind,param = pair
    derived = sites.dup
    minimum = bind.value.elements.count { |item| !(Prism::SplatNode === item) }
    branch = producer.body.body[-2]
    if minimum.positive? && Prism::IfNode === branch && Array.instance_method(:empty?).owner.equal?(Array)
      test = branch.predicate
      prefix = producer.body.body[0...-2]
      escaped = prefix.any? do |stmt|
        stmt.breadth_first_search { |n| Prism::LocalVariableReadNode === n && n.name == param }
      end
      if !escaped && Prism::CallNode === test && test.name == :empty? && !test.block && !test.arguments &&
          Prism::LocalVariableReadNode === test.receiver && test.receiver.name == param
        loc = test.location
        return if derived.key?(loc.start_offset)
        derived[loc.start_offset] = {role: :nonempty,source:sha,boot:,end:loc.end_offset,minimum:,
          dispatch:["Array#empty?"],hold:[],dependencies:[edge,bind.location.start_offset,param]}
      end
    end
    producer.body.breadth_first_search do |n|
      if Prism::CallNode === n && n.name == :count && Prism::LocalVariableReadNode === n.receiver &&
          n.receiver.name == param && n.receiver.depth.zero?
        loc = n.receiver.location
        return if derived.key?(loc.start_offset)
        derived[loc.start_offset] = {role: :receiver,source:sha,boot:,end:loc.end_offset,exact:"::Array",
          dispatch:["Array#count"],hold:[],dependencies:[edge,bind.location.start_offset,param]}
      end
      false
    end
    return if derived.size == sites.size
    proof = PluckPrefix.solve(producer,boot,derived)
    proof&.merge(context:{edge:,param:,local:bind.name,minimum_at_entry:minimum,element:nil},
      requires:proof[:requires]+", fresh array, stable dispatch, no reflective mutation or singleton overrides")
  end
end
