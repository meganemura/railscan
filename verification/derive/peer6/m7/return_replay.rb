require_relative "forward_catalog"

def return_replay(base,out,sites)
  idx=catalog(base)
  Dir.mkdir(out)
  FileUtils.cp_r("#{base}/sig",out)
  %w[certificate.json decoded.json].each{|f|FileUtils.cp("#{base}/#{f}",out)}
  edits=Hash.new{|h,k|h[k]=[]}
  links={}
  idx.each do |key,(path,m,l)|
    target=l||key
    next unless sites.key?(target)
    raise unless m.overloads.one? && m.name==idx.fetch(target)[1].name
    ret=m.overloads.first.method_type.type.return_type
    raise unless ret.to_s=="untyped"
    edits[path]<<[ret.location.start_pos,ret.location.end_pos,sites.fetch(target)[1]]
    links[key]=target
  end
  raise unless links.values.tally==sites.transform_values{3}
  edits.each do |path,list|
    raw=File.read(path)
    list.sort.reverse_each{|lo,hi,s|raw[lo...hi]=s}
    File.write(path.sub(base,out),raw)
  end
  yield if block_given?
  after=catalog(out)
  b,names=builder(out)
  good=links.map do |key,target|
    owner,method=key.split(/[.#]/)
    name=names.fetch(owner)
    m=(key.include?("#") ? b.build_instance(name) : b.build_singleton(name)).methods.fetch(method.to_sym)
    body,ty,parents=sites.fetch(target)
    old=branches(idx.fetch(key)[1]).first
    raise key unless bound(m,owner) && old.end_with?(" -> untyped") &&
      m.method_types.map(&:to_s)==branches(after.fetch(key)[1]) &&
      branches(after.fetch(key)[1])==[old.delete_suffix("untyped")+ty]
    deps=parents+[sites.keys.index(target)+1]
    {body:body,cert:{target:target,resolved:after.fetch(key)[2]||key,expected:ty,
      decoded:m.method_types.first.type.return_type.to_s,needs:deps,active:deps}}
  end
  [links,after,good]
end
