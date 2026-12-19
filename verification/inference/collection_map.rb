# frozen_string_literal: true
require "rbs"

module CollectionMap
  module_function

  def member(block)
    if Prism::BlockArgumentNode === block
      return block.expression.unescaped.to_sym if Prism::SymbolNode === block.expression
      return
    end
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters
    args = block.parameters.parameters&.compact_child_nodes
    return unless args&.one? && Prism::RequiredParameterNode === args.first
    return unless Prism::StatementsNode === block.body && block.body.body.one?
    call = block.body.body.first
    return unless Prism::CallNode === call && !call.arguments && !call.block && !call.safe_navigation?
    return unless Prism::LocalVariableReadNode === call.receiver && call.receiver.name == args.first.name
    call.name
  end

  def edge(klass,fn,path,models,probes)
    return if fn.receiver || fn.parameters || !(Prism::StatementsNode === fn.body && fn.body.body.one?)
    entry = ReaderBoot.resolve(klass,fn.name)
    return unless entry && entry.owner == klass && entry.source_location == [path,fn.location.start_line]
    call = fn.body.body.first
    return unless Prism::CallNode === call && [:map,:filter_map].include?(call.name) && !call.safe_navigation? && !call.arguments
    return unless ReaderCycle.plain?(call.receiver)
    name = member(call.block) or return
    link = call.receiver.name
    return unless models[klass.name]&.one?
    rows = models[klass.name].first.fetch("associations").select { _1["name"] == link.to_s }
    return unless rows.one?
    assoc = rows.first
    return unless assoc["collection"] && !assoc["held"] && assoc["macro"] == "has_many"
    return unless ReaderBoot.resolve(klass,link)&.owner.equal?(klass.send(:generated_association_methods))
    ref = klass.reflect_on_association(link)
    proxy = probes[[klass,link]]
    return unless ref && !ref.polymorphic? && ref.klass.name == assoc["model"] && ref.macro == :has_many
    return unless proxy.is_a?(ActiveRecord::Associations::CollectionProxy) && proxy.proxy_association.reflection.equal?(ref)
    return unless proxy.method(call.name).owner.equal?(Enumerable) && proxy.method(:each).owner.equal?(ActiveRecord::Delegation)
    return unless ref.klass.public_method_defined?(name)
    {op:call.name,assoc:,dep:[assoc["model"],name],site:call.location.start_offset,
      block_input:"::#{assoc['model']}",requires:"standard Enumerable and Symbol#to_proc, exact yielded classes"}
  end

  def project(edge,answers)
    child = answers[edge[:dep]]
    return unless child&.settled?
    types = child.values.to_a.sort
    return unless (types - %w[::Integer ::String nil]).empty?
    types.delete("nil") if edge[:op] == :filter_map
    return if types.empty?
    result = "::Array[#{types.join(' | ')}]"
    RBS::Parser.parse_type(result)
    Inference::Answer.new(Set[result].freeze,Set.new.freeze)
  end
end
