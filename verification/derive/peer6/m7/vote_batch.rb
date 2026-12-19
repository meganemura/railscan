require_relative "forward_catalog"
root = ARGV.fetch(0)
# Enumerate concrete tag transitions instead of copying the three-state fold.
def possible(history)
  history.reduce([:text,:nil,:other]) do |prior,event|
    prior.flat_map do |v|
      case event
      when "reload" then [:text]
      when "saveOther" then [v,:text]
      when "dirty" then [v,:nil]
      when "opaqueWrite" then [:text,:nil,:other]
      else raise event
      end
    end.uniq
  end
end
events = %w[reload saveOther dirty opaqueWrite]
traces = (0..2).flat_map { |n| events.repeated_permutation(n).to_a }
rows = []
expect = []
traces.product(traces).each do |a,b|
  rows << {required:[1,2],supplied:[[1,a],[2,b]]}
  values = possible(a) | possible(b)
  expect << (values.include?(:other) ? "unknown" : values.include?(:nil) ? "nullable" : "clean")
end
h = ["reload"]
rows.concat([{required:[],supplied:[]},{required:[1,2],supplied:[[1,h]]},
  {required:[1],supplied:[[1,h],[2,h]]},{required:[1,1],supplied:[[1,h],[1,h]]},
  {required:[1,2],supplied:[[2,h],[1,h]]}])
expect.concat(["unknown"]*5)
file = "#{root}/inventory.json"
File.write(file,JSON.generate(rows))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/VoteBatch.lean",file)
raise log unless ok.success?
puts log.lines[0...-1]
options = %w[clean nullable unknown].to_h do |name|
  tree = RBS::Parser.parse_signature(File.read("#{root}/full_#{name}.rbs")).last
  members = tree.select { |d| d.name.to_s == "::Story" }.flat_map(&:members)
  matches = members.grep(RBS::AST::Members::MethodDefinition).select { |m| m.name == :save_suggested_title_for_user! }
  raise unless matches.length == (name == "unknown" ? 0 : 1)
  [name,matches.first&.overloads&.first&.method_type&.type&.return_type&.to_s]
end
actual = JSON.parse(log.lines.last).map { |t| t && RBS::Parser.parse_type(t).to_s }
raise unless actual == expect.map { |s| options.fetch(s) }
p expect.take(441).tally
File.write("#{root}/checked.json",JSON.generate(actual))
