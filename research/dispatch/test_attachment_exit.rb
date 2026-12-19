require "active_support"
require "active_support/core_ext/module/delegation"
class ProjectionProxy
  attr_accessor :target
  delegate_missing_to :target, allow_nil: true
end
proxy=ProjectionProxy.new
proxy.target=Struct.new(:variable?,:variant).new(true,:image)
raise unless proxy.variable?
proxy.target=nil
raise unless proxy.variant.nil?
class ChangedWriter
  def attachment=(value)
    :changed
  end
end
writer=ChangedWriter.new
raise unless (writer.attachment=nil).nil?
raise unless writer.public_send(:attachment=,nil)==:changed
puts "nil after guard, public_send returns override"
