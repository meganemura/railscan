require_relative "rescue_records"
def extract(body)
  tree = Prism.parse("respond(#{body})")
  raise unless tree.success?
  arg = tree.value.statements.body.first.arguments.arguments.first
  RescueRecords.record(arg, nil, "test.rb", [], {})
end
raise unless extract('error: "bad"')[:fields] == {"error"=>"::String"}
raise if extract("error: err.code") || extract('error: "a", **more') || extract('error: "a", error: "b"')
puts "rescue record checks OK"
