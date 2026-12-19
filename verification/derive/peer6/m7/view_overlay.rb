require_relative "forward_catalog"
base,ed,md,ys,out=ARGV
roots=[base,ed,md,ys]
pins=%w[350d3e7e6327a9a9421c21df30779a16d5c599338c299d148b89ec5640fdc06e dac95929bc34146bed40ce6abf2d889f3f97ddd29b172f751d925cbc7798edaa c4818adf4840d71dfcb5ae601c1c2b36f18ae45e0128da7c4d6282a9e15deb36 28b355cf927482fe1577ee3e3e23976376fa209a9ea49da3b483d322eacf2338]
ledgers=roots.zip(pins).map do |root,h|
  a,b=JSON.parse(pin("#{root}/certificate.json",h))
  raise unless a==b
  a
end
files=roots.map{|r|Dir.chdir(r){Dir.glob("sig/**/*.rbs").sort}}.uniq
raise unless files.one?
diffs={}
files.first.each do |path|
  values=roots.map{|r|File.readlines("#{r}/#{path}")}
  raise unless values.map(&:length).uniq.one?
  values.first.each_index do |i|
    v=values.map{|x|x[i]}
    next if v.uniq.one?
    raise path unless v.all?{|s|s.start_with?("  def ")} && v.map{|s|s.split(":",2).first}.uniq.one?
    diffs[[path,i]]=v
  end
end
raise diffs.size.to_s unless diffs.size==233
cert={}
ledgers.first.each_index do |i|
  xs=ledgers.map{|l|l[i]}
  next if xs.uniq.one?
  raise unless xs.map{|e|e.except("branches")}.uniq.one?
  cert[i]=xs.map(&:to_json)
end
raise unless cert.size==15
Dir.mkdir(out)
def compose(v,mask,checks)
  base=v.first
  a=base
  v.drop(1).each_with_index do |b,j|
    next if mask[j]==0
    key=[base,[a,b]]
    raise if a!=base && b!=base && a!=b
    a=b if a==base
    checks[key]=a
  end
  a
end
checks={}
summary=(0...8).map do |mask|
  path="#{out}/#{mask}"
  Dir.mkdir(path)
  FileUtils.cp_r("#{base}/sig",path)
  edits=0
  diffs.group_by{|(file,_),_|file}.each do |file,pairs|
    lines=File.readlines("#{path}/#{file}")
    pairs.each do |(_,i),v|
      lines[i]=compose(v,mask,checks)
      edits+=1 if lines[i]!=v.first
    end
    File.write("#{path}/#{file}",lines.join)
  end
  a=ledgers.first.dup
  cert.each{|i,v|a[i]=JSON.parse(compose(v,mask,checks))}
  decoded=ledgers.first.dup
  parsed={}
  cert.each_key do |i|
    e=ledgers.first[i]
    f,owner,side,name=JSON.parse(e.fetch("key"))
    decls=parsed[f] ||= RBS::Parser.parse_signature(File.read("#{path}/sig/#{f}")).last
    members=decls.select{|d|d.name.to_s==owner}.flat_map(&:members)
    hits=members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==name && side=="false" && m.kind==:instance}
    raise unless hits.one?
    decoded[i]=e.merge("branches"=>branches(hits.first),"visibility"=>hits.first.visibility.to_s)
  end
  raise unless a==decoded
  File.write("#{path}/certificate.json",JSON.generate([a,decoded]))
  [mask,edits,a.zip(ledgers.first).count{|x,y|x!=y}]
end
checks[["base",["first","second"]]]=nil
File.write("#{out}/choices.json",JSON.generate(checks.keys))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewOverlay.lean","#{out}/choices.json")
raise log[0,190] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==checks.values
p summary
summary.each do |mask,_,_|
  path="#{out}/#{mask}"
  abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",path,"#{path}/effective")
end
