require_relative "forward_catalog"
require "prism"
facts,plan,ledger,tails,root,out=ARGV
ts=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("templates")
hosts=JSON.parse(pin(plan,"a94a0137b9f8c9b3e61008ac63e5de8982f02a21e9053be9a04a6e2227d3a6f1"))["hosts"]
sites=JSON.parse(pin(ledger,"28d1337165939042a9c44ff99961cfd75c22a45304ab6fdd988f08c3be35bc5f")).first
packets=JSON.parse(pin(tails,"5b2d92cffac212a986d2db9384502e5d1e2377661db3b8993152d63a170325d5")).take(10).flatten
names=JSON.parse(pin("#{root}/request/joined.json","6d15f222583ede79e85f31f41bfaee1316963d0c9ff9c1f6f7ee26f483578f6c"))["origins"].map{|o|o["name"]}
calls=JSON.parse(pin("#{root}/chain.json","3378ca7666e67a79f73dd76619c14b7862b39565aabc8590ec75c4584b926887"))["calls"]
records=[]
ts.each do |t|
  next unless code=t["code"]
  parse=Prism.parse("def render_template\n"+code+"\nend")
  raise unless parse.success?
  ns=[parse.value]
  ns.each{|n|ns.concat(n.compact_child_nodes)}
  ns.grep(Prism::CallNode).each do |c|
    next if c.receiver && !Prism::SelfNode.eql?(c.receiver.class)
    next unless names.include?(c.name.to_s)
    i=records.size
    path,line,name,block=sites.fetch(i)
    raise unless [path,line,name,block]==[t["path"],c.location.start_line-1,c.name.to_s,!!c.block]
    call=calls.fetch(i)
    offset=c.location.start_offset
    found=packets.select{|p|p["site"]["caller"].values_at("path","offset","method")==[path,offset,name]}
    raise [i,found.size].inspect unless found.size==(block ? 1 : 0)
    matched=found.first&.dig("site","caller","owners") || []
    ids=matched.map{|h|hosts.index(h) or raise h}
    p [i,name,ids,call["hosts"]] if block && ids.sort!=call["hosts"].sort
    records<<{path:,offset:,name:,block:,ids:,tail:found.first}
  end
end
raise unless records.size==88 && records.count{|r|r[:block]}==26
File.write(out,JSON.generate(records))
