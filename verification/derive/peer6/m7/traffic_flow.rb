require_relative "traffic_range"
app,base,out = ARGV
def lower_flow(n)
  case n
  when Prism::MultiWriteNode
    return "gap" unless n.lefts.all? { |x| Prism::LocalVariableTargetNode === x } &&
      n.lefts.map(&:name) == [:low,:high] && !n.rest && n.rights.empty? &&
      Prism::CallNode === n.value && n.value.slice == "traffic_range"
    "pair"
  when Prism::LocalVariableWriteNode
    return "gap" unless Prism::IntegerNode === n.value || Prism::NilNode === n.value
    [:low,:high].include?(n.name) ? n.name.to_s : "keep"
  when Prism::CallNode
    return "keep" if ['Keystore.put("traffic:low", low)','Keystore.put("traffic:high", high)'].include?(n.slice)
    "gap"
  when Prism::IfNode
    return "gap" unless n.predicate.slice == "flag" && Prism::LocalVariableReadNode === n.predicate
    return "gap" if n.subsequent && !(Prism::ElseNode === n.subsequent)
    {choice:{a:lower_flow(n.statements),b:n.subsequent ? lower_flow(n.subsequent.statements) : "keep"}}
  when Prism::StatementsNode then chain(n.body)
  else "gap"
  end
end
def chain(nodes)
  nodes.map { |x| lower_flow(x) }.reduce { |a,b| {seq:{a:,b:}} } || "keep"
end
t = Prism.parse_file("#{app}/app/helpers/traffic_helper.rb")
raise unless t.success?
body = t.value.statements.body.first.body.body.grep(Prism::DefNode).find { |m| m.name == :cache_traffic! }.body.body
raise unless body.last.slice == 'Keystore.put("traffic:intensity", current_intensity(low, high))'
src = body[0...-1].map(&:slice).join("\n")
cases = ["","low = nil","high = 2","other = 1","high = nil if flag",
 "if flag; low = nil; else; low, high = traffic_range; end",
 "if flag; other = 1; else; low, high = traffic_range; end",
 "if flag; high = nil; end; low, high = traffic_range",
 "low, high = other_range","mutate(binding)","high ||= 1","high, low = traffic_range"]
rows = [chain(body[0...-1])] + cases.map do |suffix|
  tree = Prism.parse("def test(flag)\n#{src}\n#{suffix}\nend")
  raise unless tree.success?
  lower_flow(tree.value.statements.body.first.body)
end
path = "#{out}/flow.json"
File.write(path,JSON.generate(rows))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/TrafficFlow.lean",path)
puts log
raise unless ok.success? && JSON.parse(log.lines.last) == [true,true,false,false,true,false,false,true,true,false,false,false,false]
class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end
db = ActiveRecord::Base.connection
db.create_table(:keystores) { |t| t.string :key,limit:50,null:false,default:"";t.bigint :value;t.index :key,unique:true }
file = "#{app}/app/models/keystore.rb"
pin(file,"76faf8b3057db8ac17156e9a37f0585b464c1b39fd0028da726b68440b9fcefc")
load file
raise unless TrafficHelper.cached_current_intensity == 0.5
%w[votes comments stories].each { |name| db.execute("DELETE FROM #{name}") }
raise unless TrafficHelper.cache_traffic! == true
p [TrafficHelper.traffic_range,Keystore.value_for("traffic:intensity"),TrafficHelper.cached_current_intensity]
raise unless TrafficHelper.cached_current_intensity.eql?(0)
code = File.read("#{out}/full.rbs")
methods = read_methods(code)
[
  ["::TrafficHelper",:cache_traffic!,"() -> true"],
  ["::TrafficHelper",:cached_current_intensity,"() -> (::Integer | ::Float)"],
  ["::Keystore",:value_for,"(::String) -> ::Integer?"]
].each do |owner,name,signature|
  raise name.to_s unless methods.select { |m| m.take(3) == [owner,:singleton,name] }.map(&:last) == [[signature]]
end
ops = %w[store clear other interfere]
traces = (0..3).flat_map { |size| ops.repeated_permutation(size).to_a }
path = "#{out}/cache.json"
File.write(path,JSON.generate(traces))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/TrafficCache.lean",path)
puts log.lines[0...-1]
raise unless ok.success?
types = JSON.parse(log.lines.last)
key = "traffic:intensity"
observed = traces.map do |trace|
  [nil,7].product([nil,12]).map do |initial,external|
    Keystore.put(key,initial)
    trace.each do |op|
      case op
      when "store" then raise unless TrafficHelper.cache_traffic! == true
      when "clear" then Keystore.put(key,nil)
      when "other" then Keystore.put("traffic:other",17)
      when "interfere" then Keystore.put(key,external)
      end
    end
    TrafficHelper.cached_current_intensity.class.name
  end.uniq.sort
end
expect = types.map { |t| t.scan(/::(\w+)/).flatten.sort }
raise unless expect == observed
p types.tally
File.write("#{out}/cache_results.json",JSON.generate([types,observed]))
