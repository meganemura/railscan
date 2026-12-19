# frozen_string_literal: true
require_relative "setter_input"
core = File.read(Gem.loaded_specs.fetch("rbs").full_gem_path+"/core/builtin.rbs")
src = "def body=(arg); self[:body] = arg.to_s.rstrip; self.html = rendered; end"
solve = ->(text,api=core) { SetterInput.derive(Prism.parse(text).value.statements.body.first,api) }
raise unless solve.call(src).fetch(:type) == "::_ToS"
raise if solve.call(src.sub(".to_s.rstrip",""))
raise if solve.call(src.sub("rendered","rendered(arg)"))
raise if solve.call(src.sub(".to_s","&.to_s"))
raise if solve.call(src,core.gsub("() -> String","() -> untyped"))
klass = Class.new do
  def []=(key,value)
    @text = value
  end
  def rendered = @text
  attr_writer :html
end
klass.class_eval(src)
obj = klass.new
raise unless [nil,7,:abc,"x "].map { obj.public_send(:body=,_1) } == ["","7","abc","x"]
