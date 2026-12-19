require_relative "forward_catalog"
require "prism"
app,root,partition,gem_path,out=ARGV
pin(gem_path,"4412caec3a5ea2e5fdc52076724c071a81f2c0593d83b2ac8cbb8ca63b3151b0")
raise unless File.read("#{app}/Gemfile.lock").include?("concurrent-ruby (1.3.7)")
audit=JSON.parse(pin(partition,"e5aca2a80678c85c1ba6b3afd51f87182d24e40a7f7b494f155ebcc8665d653f")).first
path="test/controllers/first_runs_concurrency_test.rb"
tree=Prism.parse(pin("#{app}/#{path}","2177c88b0e77907856b98bec427064deee39afbb442dc395d084dc5a70874e6c"))
raise unless tree.success?
ns=[tree.value]
ns.each{|n|ns.concat(n.compact_child_nodes)}
assign=ns.grep(Prism::LocalVariableWriteNode).select{|x|x.name==:requests}
raise unless assign.one? && Prism::IntegerNode===assign.first.value
calls=ns.grep(Prism::CallNode)
barrier,launch=calls.select{|n|n.name==:new}.sort_by{|x|x.location.start_offset}
raise unless barrier.slice=="Concurrent::CyclicBarrier.new(requests)" &&
  launch.receiver.slice=="Thread" && launch.arguments.nil? && Prism::BlockNode===launch.block &&
  calls.any?{|x|x.name==:map && x.receiver&.slice=="requests.times" && x.block.body.body==[launch]}
[barrier,launch].each do |n|
  site=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
  raise unless audit["missing"].delete(site)
  audit["entries"]<<{site:site,deps:[path,"dispatch","effective_rbs","source","launch","native_integer"]}
end
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
File.write("#{out}/sig/cyclic_barrier.rbs",<<~RBS,mode:"wx")
  module ::Concurrent
  end
  class ::Concurrent::CyclicBarrier
    def initialize: (::Integer parties) -> void
  end
RBS
b,map=builder(out)
read=lambda do |name|
  m=b.build_singleton(map.fetch(name)).methods.fetch(:new)
  raise unless bound(m,name) && m.method_types.one?
  m.method_types.first
end
ctor=read.call("::Concurrent::CyclicBarrier")
thr=read.call("::Thread")
raise unless thr.type.required_positionals.empty? && thr.type.trailing_positionals.empty? &&
  thr.type.required_keywords.empty? && thr.block.required
r={parties:assign.first.value.value,bytes:0.size,param:ctor.type.required_positionals.first.type.to_s,
   barrier:ctor.type.return_type.to_s,args:0,block:!!launch.block,thread:thr.type.return_type.to_s}
bad=[r.merge(parties:0),r.merge(parties:2**(0.size*8-2)),r.merge(block:false),r.merge(args:1),r.merge(thread:"nil")]
file="#{out}/rows.json"
File.write(file,JSON.generate([r]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ThreadLaunch.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*bad.size
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
