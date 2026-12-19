require_relative "forward_catalog"
def check(root,todo,emit,nullable: true)
  b,n=builder(root)
  edits=Hash.new{|h,k|h[k]=[]}
  todo.each do |r|
    owner,name=r.values_at(:owner,:name)
    m=b.build_instance(n.fetch(owner)).methods.fetch(name.to_sym)
    raise r.inspect unless m.accessibility==:public && [owner,owner+"::_Record"].include?(m.defined_in.to_s) && m.defs.one?
    member=m.defs.first.member
    loc=member.location
    file=loc.buffer.name.to_s
    origin=[m.defined_in.to_s,file.delete_prefix(root+"/sig/")]
    if emit
      raise loc.source unless loc.source=="def #{name}: () -> untyped" && m.method_types.map(&:to_s)==["() -> untyped"]
      r[:origin]=origin
      edits[file]<<[loc.start_pos,loc.end_pos,loc.source.sub(/untyped$/,r.fetch(:result))]
    else
      expected="() -> "+r.fetch(:result)
      raise name unless origin==r[:origin] && branches(member)==[expected] && m.method_types.map(&:to_s)==[expected]
      next unless nullable
      type=m.method_types.first.type.return_type
      raise unless RBS::Types::Optional===type
      r[:read]=(RBS::Types::Union===type.type ? type.type.types : [type.type]).map(&:to_s)
    end
  end
  edits.each do |file,xs|
    s=File.read(file)
    xs.sort.reverse_each{|a,z,t|s[a...z]=t}
    File.write(file,s)
  end
end
