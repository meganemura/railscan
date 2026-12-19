require_relative "forward_catalog"
root,joined,chain,out=ARGV
plan,read=JSON.parse(pin("#{root}/certificate.json","fd35469aa8f2288c8de359d608af4d2543a5bc7375ace425187f40037bacb585"))
raise unless plan==read
bundle=JSON.parse(pin(joined,"d0902207b95811fc6487bf480772950ccc0e0497e34d794baebfdbb2faa65685"))
chains=JSON.parse(pin(chain,"3378ca7666e67a79f73dd76619c14b7862b39565aabc8590ec75c4584b926887"))
pin("#{root}/sig/oauth_request_value.rbs","bb8c32dacaeca9395474d281ba604386c5060ef13c4bc76a56c50ce0e334d6e9")
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
indices={"matches_for_highlight"=>0,"search"=>0,"sanitize_query_syntax"=>0,"highlight_searched_content"=>2}
changes={}
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  raw=File.read(path)
  edits=[]
  RBS::Parser.parse_signature(raw).last.each do |d|
    next unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      name=m.name.to_s
      next unless i=indices[name]
      raise unless m.overloads.one?
      p=m.overloads.first.method_type.type.required_positionals.fetch(i)
      raise unless p.type.to_s==(name=="matches_for_highlight" ? "::String" : "::String?")
      loc=p.type.location
      edits<<[loc.start_pos,loc.end_pos]
      key=[d.name.to_s,name]
      raise if changes.key?(key)
      changes[key]=[path.delete_prefix(out+"/sig/"),branches(m).first]
    end
  end
  edits.sort.reverse_each{|a,b|raw[a...b]="::oauth_request_value"}
  File.write(path,raw) unless edits.empty?
end
raise changes.size.to_s unless changes.size==23
b,n=builder(out)
ifs=b.env.interface_decls.keys.to_h{|k|[k.to_s,k]}
updated={}
changes.each do |(owner,name),(path,old)|
  d=ifs[owner] ? b.build_interface(ifs.fetch(owner)) : b.build_instance(n.fetch(owner))
  m=d.methods.fetch(name.to_sym)
  expected=old.sub(/::String\?? (?=terms|query)/,"::oauth_request_value ")
  raise [owner,name,old].inspect if old==expected || m.method_types.map(&:to_s)!=[expected] || m.defined_in.to_s!=owner
  updated[[owner,name]]=expected
end
auth=plan.select do |row|
  path,owner,side,name=JSON.parse(row["key"])
  next unless indices.key?(name)
  raise unless changes.fetch([owner,name])==[path,row["branches"].first]
  row["branches"]=[updated.fetch([owner,name])]
end
raise auth.size.to_s unless auth.size==4
File.write("#{out}/certificate.json",JSON.generate([plan,plan]))
views=0
bundle["rows"].each_with_index do |row,i|
  c=row["proj"]["candidate"]
  owner,name,origin=JSON.parse(c["key"])
  next unless name=="highlight_searched_content"
  raise unless c==bundle["decoded"][i] && owner==origin && c["branches"]==[changes.fetch([owner,name]).last]
  c["branches"]=[updated.fetch([owner,name])]
  bundle["decoded"][i]=c
  views+=1
end
raise unless views==14
File.write("#{out}/joined.json",JSON.generate(bundle))
File.write("#{out}/changes.json",JSON.generate(updated.to_a))
p [changes.size,auth.size,views]
