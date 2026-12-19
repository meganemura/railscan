# frozen_string_literal: true
require_relative "invoked_self"

# Lift exact receiver exits to wrappers under the same-model spawn axiom.
# A spawn need not preserve identity. Never infer the subclass of an
# association proxy from the class of its spawned relation.
module SpawnBindings
  module_function

  def lookup(receiver,name)
    Kernel.instance_method(:method).bind_call(receiver,name)
  rescue NameError
    nil
  end

  def build(receiver,source)
    src = File.read(source)
    digest = Digest::SHA256.hexdigest(src)
    tree = Prism.parse(src)
    raise unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    defs = nodes.grep(Prism::DefNode)
    fluent = defs.filter_map do |fn|
      next unless ShadowIndependence.derive(fn)&.fetch(:types) == ["self"]
      resolved = lookup(receiver,fn.name) or next
      next unless resolved.source_location.take(2) == [source,fn.location.start_line]
      [fn.name,resolved]
    end.to_h
    spawn = lookup(receiver,:spawn) or return {}
    return {} unless spawn.owner == ActiveRecord::SpawnMethods
    defs.filter_map do |fn|
      next unless Prism::StatementsNode === fn.body
      next if fn.breadth_first_search { |n| %i[return_node break_node rescue_modifier_node ensure_node].include?(n.type) }
      call = fn.body.body.last
      next unless Prism::CallNode === call && !call.safe_navigation? && !call.attribute_write? && !call.block
      next unless Prism::CallNode === call.receiver && !call.receiver.receiver && call.receiver.slice == "spawn"
      target = fluent[call.name] or next
      wrapper = lookup(receiver,fn.name) or next
      next unless wrapper.source_location&.take(2) == [source,fn.location.start_line]
      next unless receiver.public_methods.include?(fn.name)
      [fn.name,{tokens:[wrapper,spawn,target],source:,digest:,site:call.location.start_offset,
        method:fn.name,callee:call.name,model:receiver.model.name,verified:false,
        assumes:["ordinary spawn returns same-model relation with identical method lookup",
          "no intervening rebinding or model change","source matches loaded methods"]}]
    end.to_h
  end

  def current(receiver,proof)
    return unless proof && receiver.model.name == proof[:model]
    return unless Digest::SHA256.file(proof[:source]).hexdigest == proof[:digest]
    return unless proof[:tokens].all? { |token| lookup(receiver,token.name) == token }
    proof.except(:tokens)
  end
end
