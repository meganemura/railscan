# frozen_string_literal: true
require_relative "setter_tail"
src = <<~SOURCE
  def body=(input)
    self[:body] = input.to_s.rstrip
    self.html = rendered
  end
SOURCE
key = ["::Post",:rendered]
solve = lambda do |text,type="::String",targets=[key]|
  parsed = Prism.parse(text)
  raise unless parsed.success?
  SetterTail.derive(parsed.value.statements.body.first,"::Post",{text.index("rendered")=>targets},
    {key=>{type:,origin:"synthetic renderer"}})
end
raise unless solve.call(src).fetch(:type) == "::String"
raise if solve.call(src,"untyped") || solve.call(src,"::String",[key,key])
raise if solve.call(src.sub("self[:body]", "return nil if input.nil?; self[:body]"))
raise if solve.call(src.sub("self.html =", "self.html ||="))
klass = Class.new do
  def []=(key,value)
    @text = value
  end
  def rendered = @text.upcase
  def html=(value)
    :ignored
  end
end
klass.class_eval(src)
obj = klass.new
raise unless obj.public_send(:body=,:abc) == "ABC"
raise unless (obj.body = :abc) == :abc
