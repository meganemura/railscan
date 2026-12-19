require_relative "producer_only"

def check(expr)
  producer(Prism.parse("def probe; #{expr}; end").value.statements.body.first)
end
raise unless check("params.require(:x).permit(:a).merge(id: @actor.id)") && check("params.expect(x: [:a])")
["params.expect(x: [])","params.expect(x: [[:a]])","params.expect(:x)",
 "params.expect(x: [:a], y: [:b])","params.require(:x).permit(:a).merge",
 "params.require(:x)&.permit(:a)","params.permit(*keys)"].each { raise if check(_1) }

if defined?(ActionController::Parameters)
  pclass=ActionController::Parameters
  source=pclass.new(x:{nonexistent:"value"})
  [source.expect(x:[:nonexistent]),source.require(:x).permit(:nonexistent).merge(nonexistent:"value")].each do |result|
    raise unless pclass===result && result.permitted?
    begin
      Coupon.new(result)
      raise
    rescue ActiveModel::UnknownAttributeError
    end
  end
  raise unless Array===pclass.new(x:["a"]).expect(x:[])
  raise unless Array===pclass.new(x:[{a:1}]).expect(x:[[:a]])
  begin
    pclass.new(x:[{a:1}]).expect(x:[:a])
    raise
  rescue ActionController::ParameterMissing
  end
  puts "two rejected writes, two array shapes, one missing key"
end
