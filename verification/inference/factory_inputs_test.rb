require_relative "factory_inputs"

def factory(body)
  tree = Prism.parse("def work; #{body}; save(item, {}); end")
  raise unless tree.success?
  fn = tree.value.statements.body.first
  FactoryInputs.resolve(fn.body.body.last.arguments.arguments.first, [fn], "sample.rb", {"evidence"=>[]})
end
raise unless factory("item = Note.new(title: input)")[:types] == ["::Note"]
["item = Note.new([])", "item = Note.new if ok", "item = Note.new; item = nil",
 "item = Note.new; list.each { item = nil }", "item = Note.new { break nil }"].each do |body|
  raise body if factory(body)
end
puts "factory inputs OK"
