require_relative "tap_forward"
def solve(extra="",type="::Session",block="consume(s)",prelude="")
  src = <<~CODE
    module Flow
      def sink(x); end
      def consume(x); #{prelude}; sink(x); end
      def make(u); u.build.tap { |s| #{block} }; end
      def other(x); consume(x); end
    end
  CODE
  tree = Prism.parse(src)
  raise unless tree.success?
  mod = tree.value.statements.body.first
  queue = [mod]
  calls = {}
  queue.each do |node|
    queue.concat(node.compact_child_nodes)
    next unless Prism::CallNode === node
    calls[[node.location.start_offset,node.location.end_offset,node.name.to_s]] =
      case node.name
      when :build then ["::User#build","::Session"]
      when :tap then ["::Kernel#tap","::Session"]
      else ["::Flow##{node.name}","untyped"]
      end
  end
  TapForward.solve(mod,"Flow",calls,{["User","instance","build"]=>{types:["::Session"]}},[src,extra],{other:type})
end
results,inputs = solve
raise unless results[:make][:type] == "::Session" && inputs=={consume:"::Session",sink:"::Session"}
raise unless solve("send(:consume,nil)")[1].empty?
raise unless solve("","::Session?")[1].empty?
raise unless solve("",nil)[1].empty?
raise unless solve("","::Session","break nil")[0].empty?
raise unless solve("","::Session","consume(s)","x=nil")[1].keys == [:consume]
puts "tap forwarding tests OK"
