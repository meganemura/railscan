require_relative "forward_catalog"
app,out=ARGV
src=pin("#{app}/app/models/stats.rb","b4d0d4e2ad340ce6ac4d61480aa7fbfd1f9b1f31b742d0a17f5b79ab0401dcd9")
a="Time.new(2012, 7, 3)"
b="Time.new(2012, 7, 3, precision: 9)"
c="Time.new(2012, 7, 3, in: nil)"
raise unless src.lines[1].strip=="FIRST_MONTH = #{a}.utc.freeze"
samples=[a,b,"#{a}; #{c}","#{a}; #{b}","#{a}; Time.new(*[2012,7,3])",
         "#{a}\n#{b}", "Time.new(\n2012, 7, 3)"]
groups=[]
samples.each_with_index do |code,i|
  path=File.expand_path("#{out}/shape#{i}.rb")
  File.write(path,code)
  digest=Digest::SHA256.file(path)
  tree=Prism.parse_file(path)
  raise unless tree.success?
  nodes=[tree.value]
  nodes.each { |n| nodes.concat(n.compact_child_nodes) }
  sites=nodes.grep(Prism::CallNode).select { |n| n.name==:new && n.receiver&.slice=="Time" }
  trace=TracePoint.new(:call) do
    frame=caller_locations(2,1).first
    raise unless frame.label=="Class#new" && frame.path==path
    groups<<sites.select { |n| (n.location.start_line..n.location.end_line).cover?(frame.lineno) }.map(&:slice)
  end
  trace.enable(target:Time.instance_method(:initialize)){load path}
  raise unless Digest::SHA256.file(path)==digest
end
groups<<[]
file="#{out}/sites.json"
File.write(file,JSON.generate(groups))
log,status=Open3.capture2e("lean","--run","#{__dir__}/TimeConsensus.lean",file)
raise log unless status.success?
results,refined=log.lines.last(2).map { |line| JSON.parse(line) }
p results,refined
raise unless results==[true,false,true,true,nil,nil,nil,nil,true,false,nil,nil]
raise unless refined==[true,false,true,true,nil,nil,true,true,true,false,true,nil]
adverse=["Time.new(*args)","Time.new(*[2012,7,3], precision: 9)",
         "Time.new(2012, 7, 3, **opts)","Time.new(2012, 7, n)"]
File.write(file,JSON.generate(groups+adverse.map{|x|[a,x]}))
log,status=Open3.capture2e("lean","--run","#{__dir__}/TimeConsensus.lean",file)
raise log unless status.success? && JSON.parse(log.lines.last)==refined+[nil]*4
