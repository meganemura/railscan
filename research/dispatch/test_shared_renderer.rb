require "active_support"
require "active_support/core_ext/module/attribute_accessors"
class SharedDemo
  mattr_accessor :renderer, default: Object.new
end
instance=SharedDemo.new
raise if instance.renderer.respond_to?(:call)
factory=-> { Object.new }
raise unless SharedDemo.public_send(:renderer=,factory).equal?(factory)
raise unless instance.renderer.equal?(factory)
instance.renderer=nil
raise unless SharedDemo.renderer.nil?
puts "external instance write invalidates class read"
