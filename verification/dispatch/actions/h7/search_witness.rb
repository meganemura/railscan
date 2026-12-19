# Confirm the direct argument expression independently at each recorded site.
require "prism"
require "json"
require "digest"
root="tmp/allbool"
data=JSON.parse(File.read(ARGV.fetch(0))).find{|r|r["id"]=="::Search#invalid"}
raise unless data["other"].empty? && data["sites"].size==9
seen=[]
data["sites"].each do |path,line,name,reached,arg,_|
  raise unless name=="invalid" && reached==[data["id"]] && arg==["str","::String"]
  source=File.read("#{root}/#{path}")
  found=[]
  walk=lambda do |node|
    if Prism::CallNode===node && node.name==:invalid && node.message_loc.start_line==line
      found<<node
    end
    node.compact_child_nodes.each{|child|walk.call(child)}
  end
  result=Prism.parse(source)
  raise unless result.success?
  walk.call(result.value)
  raise unless found.one?
  node=found.first
  args=node.arguments.arguments
  raise unless args.one? && Prism::StringNode===args.first && !node.block
  seen<<[path,node.location.start_offset,node.location.end_offset,Digest::SHA256.hexdigest(source)]
end
raise unless seen.uniq.size==9
# External inputs can store a different value before a later failure.
klass=Class.new do
  attr_reader :invalid_because
  def invalid(reason)
    @invalid_because=reason
    raise ArgumentError
  end
end
sample=klass.new
begin
  sample.invalid(:external)
rescue ArgumentError
  raise unless sample.invalid_because==:external
end
File.write(ARGV.fetch(1),JSON.pretty_generate({seen:,requires:%w[closed_entries stable_lookup all_writes default_reader],verified:false}))
p seen.map(&:first).tally
