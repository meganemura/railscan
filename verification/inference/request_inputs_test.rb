require_relative "request_inputs"

def shape(expr)
  tree = Prism.parse(expr)
  raise unless tree.success?
  RequestInputs.record(tree.value.statements.body.first)
end

raise unless shape('{b: "ok", a: "x"}') == "{ a: ::String, b: ::String }"
['{a: "x", **unknown}', '{a: nil}', '{"a" => "x"}', '{a: "x", a: "y"}', '{a: params[:a]}'].each do |expr|
  raise expr if shape(expr)
end
puts "request record checks OK"
