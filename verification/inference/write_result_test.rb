require_relative "write_result"
class Sink
  def []=(key,value)
    :ignored
  end
end
raise unless (Sink.new[:k] = "v") == "v"
raise unless Sink.new.[]=(:k,"v") == :ignored

def solve(body, extra="")
  tree = Prism.parse("def f; #{body}; end")
  raise body unless tree.success?
  settings = WriteResult.settings({"config/initializers/example.rb"=>'Rails.application.config.label = ENV["LABEL"]'+"\n"+extra})
  WriteResult.derive(tree.value.statements.body.first,settings)&.fetch(:result)
end
raise unless solve('target[:k] = "v"') == "::String"
raise if solve('target.[]=(:k,"v")')
raise if solve('target&.value = "v"')
raise if solve('return 1 if x; target.value = "v"')
source = 'target[:k] = Rails.application.config.label'
raise unless solve(source) == "(::String | nil)"
raise unless solve(source,"Rails.application.config.other += [1]") == "(::String | nil)"
raise if solve(source,"Rails.application.config.label ||= 1")
raise if solve(source,"Rails.application.config.label = 2")
raise if solve(source,"Rails.application.config.send(:label=,2)")
puts "write results OK"
