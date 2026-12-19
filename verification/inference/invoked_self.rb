# frozen_string_literal: true
require_relative "shadow_independence"

# A snapshot of a single resolved method. Only a call through that
# binding, or a newly checked equivalent lookup, may consume the proof.
module InvokedSelf
  module_function
  def snapshot(receiver,name)
    bound = Kernel.instance_method(:method).bind_call(receiver,name)
    path,line = bound.source_location
    return unless path && File.file?(path) && bound.original_name == name
    rows = ShadowIndependence.scan(path).select { _1[:line] == line && _1[:name] == name }
    return unless rows.one? && rows.first.dig(:proof,:types) == ["self"]
    klass = Kernel.instance_method(:class).bind_call(receiver)
    receiver_name = Module.instance_method(:name).bind_call(klass)
    owner_name = Module.instance_method(:name).bind_call(bound.owner)
    return unless receiver_name && owner_name
    [bound,rows.first.merge(owner:owner_name,receiver:receiver_name,
      requires:"source corresponds to loaded definition; ordinary dispatch at capture",verified:false)]
  rescue NameError, TypeError
    nil
  end

  def current(receiver,name,previous)
    return unless previous
    match = snapshot(receiver,name)
    return unless match && match[0] == previous[0] && match[1] == previous[1]
    match.last
  end
end
