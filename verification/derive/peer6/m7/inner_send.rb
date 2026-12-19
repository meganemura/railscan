require_relative "forward_catalog"
facts,rows,root,out=ARGV
ns=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("namespaces")
index=ns.to_h{|r|[r.fetch("name"),r]}
raise unless index.size==ns.size
require_relative "send_path"
b,keys=builder(root)
cat=catalog(root)
cert=JSON.parse(pin(rows,"9dd739b123533140d1bd342ebe4b48b4abeab214f01bece6bf0032951c3b048d")).filter_map do |h,o,m,*|
  next unless o.end_with?("::HelperMethods")
  path=walk(index,h).uniq.map do |k|
    defs=index.fetch(k).fetch("defined_methods").select{|r|!r.fetch("singleton") && r.fetch("name")==m}
    raise if defs.size>1
    hit=defs.first
    raise if hit && hit.fetch("parameters")!=[]
    ["::"+k,!!hit]
  end
  inner=b.build_instance(keys.fetch("::"+h)).methods.fetch(m.to_sym)
  raise unless inner.accessibility==:private
  owner=inner.defined_in.to_s
  type=inner.method_types.map(&:to_s)
  raise unless type.size==1 && type==branches(cat.fetch("#{owner}##{m}")[1])
  outer=branches(cat.fetch("::#{o}##{m}")[1])
  block=" ?{ (?) -> untyped } -> "
  ret=type.first.delete_prefix("()"+block)
  raise unless type==["()"+block+ret] && outer==["(*bot, **bot)"+block+ret] && ret!="untyped"
  {host:h, wrapper:o, name:m, path:path.map{|k,v|{key:k,hit:v}}, owner:, inner:ret, outer:outer.first.delete_prefix("(*bot, **bot)"+block)}
end
raise unless cert.size==121
File.write(out,JSON.generate(cert))
p cert.map{|x|x.values_at(:owner,:inner)}.tally
