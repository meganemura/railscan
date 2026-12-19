require "prism"
require "json"
require "digest"
root = ARGV.fetch(0)
report = JSON.parse(File.read("#{root}/rounds.json"))
file = "app/controllers/example_controller.rb"
src = File.binread("#{root}/#{file}")
raise unless report.fetch("hashes").fetch(file) == Digest::SHA256.hexdigest(src)
methods = Prism.parse(src).value.statements.body.first.body.body
first,last = report["rounds"].values_at(0,-1)
edges = last["left"]["calls"].map do |c|
  line = c["start"]["line"]
  enclosing = methods.select { _1.location.start_line <= line && line <= _1.location.end_line }
  raise unless enclosing.one? && c["method_decls"].one?
  ["::ExampleController##{enclosing.first.name}",c["method_decls"].first,c["start"]]
end
root_decl = "::ActionController::Instrumentation#redirect_to"
lost = [root_decl]
layers = []
loop do
  more = edges.filter_map { |caller,target,_| caller if lost.include?(target) }.uniq - lost
  break if more.empty?
  lost.concat(more)
  layers << more
end
raise unless layers.map(&:size) == [2,2,1]
base = first["rbs"].lines
restored = last["rbs"].lines.map.with_index do |line,i|
  name = line[/^  def (\w+):/,1]
  name && lost.include?("::ExampleController##{name}") ? base.fetch(i) : line
end.join
raise unless restored == first["rbs"]
puts layers.inspect
File.write("#{root}/retraction.json",JSON.pretty_generate({edges:,layers:,restored:}))
