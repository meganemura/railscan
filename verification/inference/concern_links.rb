# frozen_string_literal: true
require "prism"
require "digest"
require "rbs"

module ConcernLinks
  module_function

  # The only truthy alternatives here are AR instances.
  def walk(node,host,edges,exits,&resolve)
    case node
    when Prism::SelfNode
      [[host],false]
    when Prism::OrNode
      lhs = walk(node.left,host,edges,exits,&resolve)
      return unless lhs
      return lhs unless lhs.last
      rhs = walk(node.right,host,edges,exits,&resolve)
      return unless rhs
      [lhs.first | rhs.first,rhs.last]
    when Prism::CallNode
      return if node.arguments || node.block || node.attribute_write?
      receiver = node.receiver ? walk(node.receiver,host,edges,exits,&resolve) : [[host],false]
      return unless receiver
      if receiver.last && !node.safe_navigation?
        return if nil.respond_to?(node.name,true) || nil.method(:method_missing).owner != BasicObject
        exits << [node.location.start_offset,node.name,"NilClass","NoMethodError"]
      end
      if resolve && receiver.first == [host] && (node.receiver.nil? || Prism::SelfNode === node.receiver)
        result = resolve.call(host,node,edges,exits)
        return result if result
      end
      types = receiver.first.map do |owner|
        ref = owner.reflect_on_association(node.name)
        return unless ref && [:has_one,:belongs_to].include?(ref.macro) && !ref.polymorphic?
        impl = owner.instance_method(node.name)
        declaring = ref.active_record
        return unless owner <= declaring && impl.owner.equal?(declaring.generated_association_methods)
        target = ref.klass
        return unless target.name && target < ActiveRecord::Base
        edges << [owner.name,node.name,ref.macro,target.name,node.location.start_offset,impl.source_location,node.location.end_offset,declaring.name]
        target
      end
      [types.uniq,true]
    end
  end

  def derive(mod,fn,hosts,boot:,unnamed:,closed:,&resolve)
    return unless boot && !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    contexts = hosts.to_h do |host|
      edges = []
      exits = []
      result = walk(fn.body.body.first,host,edges,exits,&resolve) if host.name && host < ActiveRecord::Base &&
        host.method_defined?(fn.name) && host.instance_method(fn.name).owner.equal?(mod)
      [host.name,{types:result&.first&.map(&:name),nullable:result&.last,edges:,exits:}]
    end
    rbs = nil
    if closed && unnamed == 0 && !hosts.empty? && hosts.size == contexts.size && contexts.values.all? { _1[:types] }
      types = contexts.values.flat_map { _1[:types] }.uniq.sort.map { "::#{_1}" }
      type = types.one? ? types.first : "(#{types.join(' | ')})"
      type += "?" if contexts.values.any? { _1[:nullable] }
      rbs = "def #{fn.name}: () -> #{type}"
      RBS::Parser.parse_signature("module #{mod.name}\n  #{rbs}\nend")
    end
    {boot:,unnamed:,closed:,contexts:,rbs:,source:Digest::SHA256.hexdigest(fn.slice),verified:false,
      requires:"matching loaded definition, complete receiver set including subclasses, stable AR reflection, ordinary nil dispatch and generated readers, normal completion"}
  end
end
