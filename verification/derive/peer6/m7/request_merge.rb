require_relative "forward_catalog"
base,query,status,out=ARGV
changes=JSON.parse(pin("#{query}/changes.json","2b447bd4eff48c7cd55e5bb9ac782baca3ecee4708dcc356da213b98033773f0")).to_h
toggle=JSON.parse(pin("#{status}/toggle.json","e140b91294a815a4d800be5ca0bbb8fe129960dd0d15c46074c76a40ecd9c3b3")).fetch("original")
pin("#{query}/certificate.json","fad055185d94de0249c3fe18a221c7544e4aea6b71418c5dd0489bce6b12f13a")
[base,status].each{|r|pin("#{r}/certificate.json","fd35469aa8f2288c8de359d608af4d2543a5bc7375ace425187f40037bacb585")}
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{query}/certificate.json",out)
rows=[]
paths=[base,query,status].map{|r|Dir.glob("sig/**/*.rbs",base:r).sort}.uniq
raise unless paths.one?
paths.first.each do |path|
  raw=[base,query,status].map{|r|File.readlines("#{r}/#{path}")}
  raise unless raw.map(&:size).uniq.one?
  joint=raw.first.zip(*raw.drop(1)).each_with_index.map do |(b,q,t),i|
    next b if b==q && b==t
    value=q==b ? t : q
    rows<<{path:,line:i+1,base:b,query:q,status:t,joint:value}
    value
  end
  File.write("#{out}/#{path}",joint.join)
  raise path unless File.readlines("#{out}/#{path}")==joint
end
raise unless rows.count{|r|r[:base]!=r[:query]}==23 && rows.count{|r|r[:base]!=r[:status]}==22
file="#{out}/merge.json"
File.write(file,JSON.generate(rows))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/RequestMerge.lean",file)
raise log unless ok.success?
b,n=builder(out)
ifs=b.env.interface_decls.keys.to_h{|k|[k.to_s,k]}
toggle.each{|owner,(_,old)|changes[[owner,"toggle!"]]=old.sub(/untyped\z/,"bool?")}
changes.each do |(owner,name),expected|
  defn=ifs[owner] ? b.build_interface(ifs.fetch(owner)) : b.build_instance(n.fetch(owner))
  m=defn.methods.fetch(name.to_sym)
  raise owner unless m.defined_in.to_s==owner && m.method_types.map(&:to_s)==[expected]
  if name=="toggle!"
    raise unless defn.methods.fetch(:save).method_types.map{|t|t.type.return_type.to_s}==["bool?"]
  end
end
p [paths.first.size,rows.size,rows.map{|r|r[:path]}.uniq.size]
