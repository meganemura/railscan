require_relative "forward_catalog"
app,out=ARGV
def shape(node)
  args=node.arguments&.arguments || []
  return "unknown" if node.block
  return "one" if args.empty?
  return "unknown" unless args.one?
  a=args.first
  return "unknown" if Prism::KeywordHashNode===a || Prism::ForwardingArgumentsNode===a
  return "many" unless Prism::SplatNode===a
  return "unknown" unless Prism::ArrayNode===a.expression
  items=a.expression.elements
  return "one" if items.empty?
  items.one? && Prism::IntegerNode===items.first ? "many" : "unknown"
end
def calls(src)
  parsed=Prism.parse(src)
  raise unless parsed.success?
  nodes=[parsed.value]
  nodes.each{|n| nodes.concat(n.compact_child_nodes)}
  nodes.grep(Prism::CallNode).select{|n|%i[first last sample].include?(n.name)}
end
sites=[]
Dir.glob("#{app}/app/**/*.rb").sort.each do |file|
  src=File.binread(file)
  nodes=calls(src)
  nodes.each do |n|
    line=n.location.start_line
    group=nodes.select{|o|o.name==n.name && (o.location.start_line..o.location.end_line).cover?(line)}
    sites<<[file,Digest::SHA256.hexdigest(src),line,n.location.start_offset,n.name,group.map{|o|shape(o)}]
  end
end
groups=sites.map(&:last)
controls=[]
%w[first last sample].each do |name|
  ["","(0)","(*[])","(*[1])","(*args)","; a.#{name}(1)"].each do |suffix|
    controls<<calls("a.#{name}#{suffix}").map{|n|shape(n)}
  end
end
File.write("#{out}/array-sites.json",JSON.generate(sites))
path="#{out}/array-input.json"
File.write(path,JSON.generate(groups+controls+[[]]))
log,status=Open3.capture2e("lean","--run","#{__dir__}/ArrayChoice.lean",path)
raise log unless status.success?
answers=JSON.parse(log.lines.last)
p answers.take(groups.size).tally
raise unless answers.drop(groups.size)==%w[one many one many unknown unknown]*3+["unknown"]
raise unless answers.take(groups.size).tally=={"one"=>84,"many"=>5}
%w[first last sample].each do |name|
  [[],[nil],[false],[[1]],[1,2]].each do |xs|
    one=xs.public_send(name)
    raise unless xs.empty? ? one.nil? : xs.include?(one)
    [0,1,3].each do |count|
      many=xs.public_send(name,count)
      raise unless Array===many && many.all?{|v|xs.include?(v)}
    end
  end
  # The original nonempty fact does not survive argument evaluation.
  xs=[1]
  raise unless xs.public_send(name,*xs.clear).nil?
end
