require_relative "forward_catalog"
require "prism"
facts,blocks,out=ARGV
ts=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["templates"]
rows=JSON.parse(pin(blocks,"0cc9cbfb3342b9524578d57911089e9c3782ed365f51310c11f79df0704791f4"))
lookup={}
ts.each do |t|
  next unless code=t["code"]
  ns=[Prism.parse("def render_template\n"+code+"\nend").value]
  ns.each{|n|ns.concat(n.compact_child_nodes)}
  ns.grep(Prism::CallNode).each do |n|
    lookup[[t["path"],n.location.start_offset,n.name.to_s]]=n
  end
end
spans=rows.map do |r|
  call=lookup.fetch(r.values_at("path","offset","name"))
  b=call.block
  last=b&.body&.body&.last
  {finish:call.location.end_offset,opening:b&.location&.start_offset,
   last:last&.location&.start_offset,stop:last&.location&.end_offset}
end
File.write(out,JSON.generate(spans))
