require "active_support"
require "active_support/core_ext/module/attribute_accessors"
Renderer=Struct.new(:value) { def render(_) = value }
class Parent
  cattr_accessor(:preview_renderer) { Renderer.new("html") }
  def output = preview_renderer.render("source")
end
class Child < Parent; end
raise unless Parent.new.output=="html"
Child.preview_renderer=Renderer.new(:unexpected)
raise unless Parent.new.output==:unexpected
Child.new.preview_renderer=Renderer.new(3)
raise unless Parent.new.output==3
p ActiveSupport.version.to_s
