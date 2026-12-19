require "digest"
require "prism"
Rails.application.eager_load!
def definition(m)
  file,line = m.source_location
  ast = Prism.parse_file(file)
  raise unless ast.success?
  node = ast.value.breadth_first_search { |n| n.is_a?(Prism::DefNode) && n.location.start_line == line && n.name == m.name }
  [node.body.body.last,{owner:m.owner.name,method:m.name,line:,sha:Digest::SHA256.file(file).hexdigest,body:Digest::SHA256.hexdigest(node.slice)}]
end
loop_class = ActionCable.server.event_loop.class
post,p1 = definition(loop_class.instance_method(:post))
raise unless post.slice == "@executor << task"
spawn = loop_class.instance_method(:spawn)
_,p2 = definition(spawn)
tree = Prism.parse_file(spawn.source_location.first)
fn = tree.value.breadth_first_search { |n| n.is_a?(Prism::DefNode) && n.location.start_line == p2[:line] }
init = fn.breadth_first_search { |n| n.is_a?(Prism::InstanceVariableOrWriteNode) && n.name == :@executor }
raise unless init.value.name == :new && init.value.receiver.is_a?(Prism::ConstantPathNode)
pool = Object.const_get(init.value.receiver.slice)
tail,p3 = definition(pool.instance_method(:<<))
raise unless tail.is_a?(Prism::SelfNode)
facts = ActionCable::Channel::Base.descendants.filter_map do |klass|
  m = klass.instance_method(:subscribed)
  next unless m.owner == klass && m.source_location.first.start_with?(Rails.root.to_s+"/app/")
  call,p4 = definition(m)
  next unless call.name == :stream_for && !call.receiver && !call.block
  next unless [:stream_for,:stream_from].all? { klass.instance_method(_1).owner == ActionCable::Channel::Streams }
  send1,p5 = definition(klass.instance_method(:stream_for))
  send2,p6 = definition(klass.instance_method(:stream_from))
  raise unless send1.name == :stream_from && send2.name == :post && send2.receiver.slice == "connection.server.event_loop"
  {key:["::"+klass.name,"instance","subscribed"],pool:pool.name,dependencies:[p4,p5,p6,p1,p2,p3],
   assumptions:["standard stream_from early nil if unsubscribed","same server loop and executor throughout",
    "post forwards enqueue result; asynchronous block does not supply caller result","ordinary constant and method dispatch"],accepted:false}
end
File.write("stream.json",JSON.pretty_generate(facts))
