require_relative "request_graph"

sites = {"a"=>[[:request],["b"]],"b"=>[["a"]],"c"=>[["c"]]}
raise unless RequestGraph.solve(sites).sort==%w[a b]
sites["b"] << [:open]
raise unless RequestGraph.solve(sites).empty?
sites["b"].pop
sites["c"] << [:request]
raise unless RequestGraph.solve(sites).sort==%w[a b c]
def classify(src)
  fn = Prism.parse("def forward(x); #{src}; end").value.statements.body.first
  RequestGraph.classify(fn.body.body.last,"app/models/m.rb",["forward",fn],false)
end
raise unless classify("local = 1; A.f(x)")=="forward"
raise unless classify("x = 1; A.f(x)")==:open
raise unless classify("A.f(params[:x])")==:open
raise unless classify("A.f(*x)")==:open
host = {"name"=>"M","extends"=>["M"]}
raise unless RequestGraph.unique_self?([host],"M")
%w[includes extends prepends].each do |k|
  raise if RequestGraph.unique_self?([host,{"name"=>"N",k=>["M"]}],"M")
end
def raw(expr)
  call = Prism.parse("A.f(#{expr})").value.statements.body.first
  RequestGraph.classify(call,"app/controllers/example.rb",nil,false)
end
raise unless raw('request.request_parameters["field"]')==:raw
raise unless raw('request.request_parameters[other]')==:open
raise unless raw('params[:field]')==:request
