require_relative "forward_catalog"
src,facts,proofs,tree,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
rows=JSON.parse(pin(proofs,"cbd34df8df1020254170121538b8b52acc599a278a8ac55b9f98e03a1bc22e56"))
DATA.each_line do |line|
  sha,path=line.split
  pin("#{src}/activerecord/lib/active_record/#{path}.rb",sha)
end
def nominal(ty)
  raise ty.to_s unless RBS::Types::ClassInstance===ty && ty.args.empty?
  ty.name.to_s
end
b,map=builder(tree)
contracts=rows[117,117].filter_map do |r|
  next unless r["present"]
  owner=r.fetch("owner")
  target=f["models"].find{|m|m["name"]==owner}["associations"].find{|a|a["name"]==r["role"]}
  domain=if r["source"]=="delegated"
    f["expansions"]["delegated_types"].select{|a|a["model"]==owner}.map{|a|"::"+a["listed"]}.sort
  else
    ["::"+target.fetch("model")]
  end
  meth=b.build_instance(map.fetch("::"+owner)).methods.fetch(r["label"].to_sym)
  raise unless meth.accessibility==:public && meth.defined_in.to_s==r["origin"] &&
    meth.method_types.one? && meth.method_types.map(&:to_s)==r.fetch("types")
  mt=meth.method_types.first
  ty=mt.type.return_type
  result=(RBS::Types::Union===ty ? ty.types : [ty]).map{|t|nominal(t)}.sort
  args=nil
  if mt.block
    block=mt.block.type
    args=block.required_positionals.map{|x|nominal(x.type)}
    raise unless !mt.block.required && args.one? && mt.to_s.include?("?{ (#{args.first}) -> void }")
  end
  {key:r,domain:domain,result:result,blockArgs:args}
end
raise unless contracts.size==107
bad=contracts.flat_map{|c|[c.merge(result:[]),c.merge(blockArgs:["Other"]),c.merge(domain:c[:domain]+["Other"])]}
Dir.mkdir(out)
path="#{out}/contracts.json"
File.write(path,JSON.generate(contracts+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(tree)},"lean","--run","#{__dir__}/ConstructorReturn.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*107+[false]*321
p [contracts.size,contracts.count{|c|c[:blockArgs]},bad.size]
__END__
e191af415ec6aa66f975a4a7a2486f41f4a36d104ab89a368fadd3dfa47b88aa reflection
0a2bb77b8f0d5f6b447e60ac2c9ec8f35b5b84c059f9044453dba4f93e439a91 associations/association
14c118054b3fcbaa8744ac16fe30bae13ed97b75544a337c68e268dc8d491d6e associations/singular_association
990881a3864bc1a6d68b0fbad931a6632b21c50c05452beef9b496d61f312e38 associations/has_one_association
3c90455e7279df62ac2acd0b813a5c02ffb1649e3a5970cef5f60c8ab0fc2848 associations/belongs_to_association
b08fdd52f23c7e4ece37c74d670e78175229fb68140f3b372aae9cb406aed32a associations/has_one_through_association
