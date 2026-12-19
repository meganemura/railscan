require_relative "../../bridge133"
root,ir,rbs,out=ARGV
raise unless Bridge133.sha(ir)=="809c265b90769759df789ca930548ec63e6af0ad8d6c27de3472b9e46156f273"
raise unless Bridge133.sha(rbs)=="70703a20e391e34abbd56dbb3fe76ec0544c3b85cc71d81cc5b46f7c52d56b34"
defs=Bridge133.inventory(root)
programs=JSON.parse(File.read(ir))
rows=RBS::Parser.parse_signature(File.read(rbs)).last.flat_map do |d|
  d.members.select { _1.name==:to_param }.map do |m|
    owner=d.name.to_s
    raise unless m.kind==:instance && m.overloads.one? && !m.visibility
    matches=defs.select { _1[:key]==[owner,"instance","to_param"] }
    raise unless matches.one? && matches.first[:signature].empty?
    r=matches.first
    file=r[:path]
    line,start,stop=r[:site]
    sha=Bridge133.sha("#{root}/#{file}")
    raise unless sha==r[:sha]
    peers=programs.select do |x|
      x.values_at("file","sha","owner","singleton","name","line","start","stop")==
        [file,sha,owner.delete_prefix("::"),false,"to_param",line,start,stop]
    end
    raise owner unless peers.one?
    p=peers.first
    call=r[:node].body.body.fetch(0)
    raise unless r[:node].body.body.one? && Prism::CallNode===call && !call.receiver && !call.arguments && !call.block
    key=[sha,call.location.start_offset,call.location.end_offset,call.name,0].join(":")
    raise [key,p["sites"]].inspect unless p["sites"]==[key]
    {id:r[:slots].last[:id],slot:r[:slots].last[:index],ir:p.fetch("ir"),key:key,
     signature:m.overloads.first.method_type.location.source,decl:m.location.source}
  end
end
raise unless rows.size==10 && rows.map { _1[:slot] }.uniq.size==10
File.write(out,JSON.pretty_generate(rows))
