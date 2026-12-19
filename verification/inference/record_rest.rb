# frozen_string_literal: true
require "prism"
require "digest"

module RecordRest
  module_function

  def find(fn,model,boot,fact)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one? && !fn.parameters
    call = fn.body.body.first
    return unless Prism::CallNode === call && call.name == :find && !call.block && !call.safe_navigation? && call.arguments&.arguments&.one?
    array = call.arguments.arguments.first
    return unless Prism::CallNode === array && !array.receiver && array.name == :Array && !array.block && array.arguments&.arguments&.one?
    return unless model < ActiveRecord::Base && model.name && model.primary_key && !model.composite_primary_key?
    relation = ["Kernel#Array","ActiveRecord::FinderMethods#find"]
    proxy = ["Kernel#Array","ActiveRecord::Associations::CollectionProxy#find"]
    nullable = false
    if fact[:targets] == proxy
      receiver = call.receiver
      return unless Prism::CallNode === receiver && !receiver.arguments && !receiver.block && !receiver.safe_navigation?
      owner = fact[:association_owner]
      return unless owner && owner < ActiveRecord::Base
      ref = owner.reflect_on_association(receiver.name)
      return unless ref && ref.macro == :has_many && ref.klass.equal?(model)
      return unless owner.instance_method(receiver.name).owner.equal?(ref.active_record.generated_association_methods)
      nullable = !!ref.options[:inverse_of]
    elsif fact[:targets] != relation
      return
    end
    return unless boot && fact[:boot] == boot && fact[:source] == Digest::SHA256.hexdigest(fn.slice) &&
      fact[:hold] == [] && fact[:dependencies]&.any? && fact[:model] == model.name
    {boot:,method:fn.name,source:fact[:source],fact:,record:"::#{model.name}",nullable:,type:"::Array[::#{model.name}#{nullable ? '?' : ''}]",
      requires:"normal array-ID lookup with scalar primary key, ordinary arrays and find semantics; no ID element inference",
      verified:false}
  end

  def split(fn,proof,edge)
    return unless proof && edge[:boot] == proof[:boot] && edge[:hold] == [] &&
      edge[:target] == [proof[:method],proof[:source]] && edge[:caller] == Digest::SHA256.hexdigest(fn.slice)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size == 2
    bind,send = fn.body.body
    return unless Prism::MultiWriteNode === bind && bind.lefts.one? && bind.rights.empty? && Prism::SplatNode === bind.rest
    head = bind.lefts.first
    rest = bind.rest.expression
    return unless Prism::LocalVariableTargetNode === head && Prism::LocalVariableTargetNode === rest && head.name != rest.name
    read = bind.value
    return unless Prism::CallNode === read && !read.receiver && !read.arguments && !read.block && read.name == proof[:method]
    return unless edge[:range] == [read.location.start_offset,read.location.end_offset]
    return unless Prism::CallNode === send && !send.safe_navigation? && !send.block &&
      Prism::LocalVariableReadNode === send.receiver && send.receiver.name == head.name
    args = send.arguments&.arguments
    return unless args && Prism::KeywordHashNode === args.last && args.last.elements.one?
    return unless args[0...-1].all? { |n| Prism::LocalVariableReadNode === n || (Prism::CallNode === n && !n.receiver && !n.arguments && !n.block) }
    pair = args.last.elements.first
    return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key &&
      Prism::LocalVariableReadNode === pair.value && pair.value.name == rest.name
    {proof:,edge:,head:"#{proof[:record]}?",rest:proof[:type],keyword:pair.key.unescaped,
      method:send.name,site:[send.location.start_offset,send.location.end_offset],verified:false,
      requires:"no mutation through reflective local access; nil receiver path remains open"}
  end
end
