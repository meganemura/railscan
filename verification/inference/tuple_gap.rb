# frozen_string_literal: true
require_relative "pluck_prefix"
require_relative "call_shape"

module TupleGap
  module_function

  def derive(fn,producer,proof,edge)
    return unless proof && edge[:boot] == proof[:boot] && edge[:hold] == [] &&
      proof[:sha] == Digest::SHA256.hexdigest(producer.slice) && proof[:method] == producer.name &&
      edge[:target] == [producer.name,proof[:sha]] && edge[:caller] == Digest::SHA256.hexdigest(fn.slice)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size == 2
    write,expr = fn.body.body
    return unless Prism::MultiWriteNode === write && !write.rest && write.rights.empty? &&
      write.lefts.all? { Prism::LocalVariableTargetNode === _1 }
    names = write.lefts.map(&:name)
    return unless names.uniq.size == names.size && names.size == proof[:columns].size
    call = write.value
    return unless Prism::CallNode === call && !call.receiver && call.name == producer.name &&
      CallShape.accepts?(CallShape.shape(producer),call) &&
      edge[:range] == [call.location.start_offset,call.location.end_offset]
    return if call.breadth_first_search { |n| !%i[call_node arguments_node local_variable_read_node].include?(n.type) ||
      (Prism::CallNode === n && !n.equal?(call)) }
    return unless Prism::CallNode === expr && expr.name == :- && !expr.block && !expr.safe_navigation? &&
      expr.arguments&.arguments&.one?
    args = [expr.receiver,expr.arguments.arguments.first]
    return unless args.all? { Prism::LocalVariableReadNode === _1 && names.include?(_1.name) }
    results = proof.fetch(:tuples).map do |tuple|
      types = args.map { tuple[names.index(_1.name)] }
      return unless types.all? { %w[::Integer ::Float].include?(_1) }
      types.include?("::Float") ? "::Float" : "::Integer"
    end
    {type:results.uniq.sort.join(" | "),edge:,proof:,names:,verified:false,
      requires:"same boot, unique stable target, standard subtraction and array destructuring"}
  end
end
