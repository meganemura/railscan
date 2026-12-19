require_relative "normal_predicate"
def check(src,return_type="bool")
  parsed = Prism.parse(src)
  raise unless parsed.success?
  NormalPredicate.read(parsed.value.statements.body.first,"::Host") do |owner,name|
    [{result:owner == "::Host" ? "::Item | nil" : return_type}]
  end
end
expr = "first.ready? || (second.ready? && third.done?)"
raise unless check(expr).map { _1[:nullable] } == [true,true,true]
raise if check(expr,"bool?") || check(expr,"untyped")
raise if check("first&.ready?") || check("first.ready? || nil")
klass = Class.new do
  def ready? = true
end
raise unless (klass.new.ready? || nil.ready?)
begin
  nil.ready?
  raise "expected unsupported nil message"
rescue NoMethodError
end
puts "normal boolean exits and exceptional path OK"
