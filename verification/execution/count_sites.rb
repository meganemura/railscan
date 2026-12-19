require_relative "lower"
require "open3"
rows = []
expected = []
pins = %w[0177eef0abefa6f61a6e6f314484ff3e6ac4da4a2b5e70b34d88c9fdec2d7a83 16190541aabeb5878a858240f672916995dc608d4d88dc4f23b75420e009c304]
raise unless ARGV.size == 4
ARGV.each_slice(2).with_index do |(path,name),idx|
  src = File.read(path)
  sha = Digest::SHA256.hexdigest(src)
  raise unless sha == pins.fetch(idx)
  d = Prism.parse(src).value.breadth_first_search { |n| Prism::DefNode === n && n.name.to_s == name }
  methods = %w[d9c18da07909797d006d37c84a1fd0884d16be9d90e6fa7a7968e75b448c34d7 434181b0332471da9f133f5912e794d6485a8e8c777493618357e57e43ddd2dd]
  raise unless Digest::SHA256.hexdigest(d.slice) == methods.fetch(idx)
  local = d.body.body.first.name
  lower = Lower.new(sha)
  tree = lower.expr(d.body)
  keys = lower.sites.map { |k| k.split(":")[3..-2].join(":") }
  direct = idx == 1
  raise unless keys.size == (direct ? 16 : 26)
  (0..5).to_a.product(direct ? [0,1,3] : [0]).each do |n,misses|
    (0..n).to_a.product(direct ? [false,true] : [false]).each do |stop,late|
      next if late && stop.zero?
      effects = 0
      action = lambda do |*|
        raise "stop" if !late && effects+1 == stop
        effects += 1
        raise "stop" if late && effects == stop
        1
      end
      cls = Class.new
      obj = cls.new
      if direct
        dir = Module.new
        file = Module.new
        dir.define_singleton_method(:entries) { |_| Array.new(misses,"other") + Array.new(n,"a-1.png") }
        file.define_singleton_method(:unlink,&action)
        cls.const_set(:Dir,dir)
        cls.const_set(:File,file)
        cls.const_set(keys[3],Module.new).const_set(keys[2].split("::").last,"base")
        obj.define_singleton_method(keys[8]) { "a" }
      else
        user = Object.new
        user.define_singleton_method(:id) { 1 }
        field = d.breadth_first_search { |node| Prism::InstanceVariableReadNode === node }.name
        obj.instance_variable_set(field,user)
        q = Class.new
        cls.const_set(keys[7],q)
        q.define_singleton_method(keys[8]) { |**| q }
        q.define_singleton_method(keys[10]) { q }
        q.define_singleton_method(keys[11]) { 1 }
        q.define_singleton_method(keys[15]) { 2 }
        q.define_singleton_method(keys[14]) { |v| v }
        q.define_singleton_method(keys[19],&action)
        obj.define_singleton_method(keys[0]) { n.times.to_h { |j| ["delete_#{j}","1"] } }
        obj.define_singleton_method(keys[21]) { {} }
        obj.define_singleton_method(keys[25]) { |_| "tail" }
        String.define_method(keys[24]) { |_| self } unless String.method_defined?(keys[24])
      end
      cls.class_eval(d.slice)
      seen = nil
      trace = TracePoint.new(:return) do |t|
        seen = t.binding.local_variable_get(local) if t.method_id == name.to_sym && t.self.equal?(obj)
      end
      result = begin
        value = trace.enable { obj.public_send(name) }
        raise unless value == (direct ? n : "tail")
        {"normal"=>{"v"=>direct ? {"num"=>{"i"=>value}} : {"str"=>{"s"=>value}}}}
      rescue RuntimeError => e
        raise unless e.message == "stop" && stop > 0
        {"raised"=>{"e"=>{"str"=>{"s"=>"stop"}}}}
      end
      raise unless effects == seen + (late ? 1 : 0) && seen == (stop.zero? ? n : stop-1)
      expected << [result,[{"num"=>{"i"=>seen}},effects]]
      rows << JSON.generate(tree:,localName:local,direct:,n:,misses:,failAt:stop,missing:false,late:)
    end
  end
end
out,status = Open3.capture2("lean","--run","CountSites.lean",stdin_data:rows.join("\n")+"\n")
abort out unless status.success?
actual = out.lines.map { |l| JSON.parse(l) }
raise [actual.size,expected.zip(actual).find { |x,y| x != y }].inspect unless actual == expected
puts "Pinned bodies 2, normal 24, raised 105 including 45 after an effect"
# Challenge the local certificate independently of execution.
mutations = [
  ->(nodes) { nodes.last[:node][:arg] = "wrong" },
  ->(nodes) { nodes.first[:node][:xs].first[:node][:arg] = "1" },
  ->(nodes) { nodes[1][:node][:xs].last[:node][:xs].last[:node][:xs].first[:node][:xs].last[:node][:arg] = "2" },
  ->(nodes) { nodes[1][:node][:xs][1][:node][:arg] = nodes.last[:node][:arg] }
]
mutations.each do |mutate|
  row = JSON.parse(rows.last,symbolize_names:true)
  mutate.call(row[:tree][:node][:xs])
  _,err,status = Open3.capture3("lean","--run","CountSites.lean",stdin_data:JSON.generate(row)+"\n")
  raise err if status.success? || !err.include?("wrong certificate class")
end
puts "Local certificate: one pinned shape, four rejected mutations"

# Withhold precisely the action that raised in each local failure case.
# These are missing-model controls, not extra Ruby comparisons.
gaps = rows.map { |l| JSON.parse(l) }.select { |r| r["direct"] && !r["late"] && r["failAt"].positive? }
raise unless gaps.size == 45
data = gaps.map { |r| JSON.generate(r.merge("missing"=>true))+"\n" }.join
out,status = Open3.capture2("lean","--run","CountSites.lean",stdin_data:data)
abort out unless status.success?
wanted = gaps.map do |r|
  k = r.fetch("failAt") - 1
  ["unknown",[{"num"=>{"i"=>k}},k]]
end
raise unless out.lines.map { |l| JSON.parse(l) } == wanted
puts "Missing action 45 unknown, prior counts retained"

# Moving the increment before the effect invalidates the strict bound.
x = 0
begin
  [1].each { x += 1; raise "after" }
rescue RuntimeError => error
  raise unless error.message == "after" && x == 1
end
