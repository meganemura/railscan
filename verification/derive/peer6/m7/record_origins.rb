require_relative "forward_catalog"
require_relative "send_path"
facts,base,out=ARGV
fs=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
ns=fs.fetch("namespaces").to_h{|r|[r.fetch("name"),r]}
models=fs.fetch("models").map{|r|r.fetch("name")}
paths=models.to_h{|h|[h,walk(ns,h).uniq]}
root="#{base}/cache"
a,b=JSON.parse(pin("#{root}/effective/effective.json","66003507dd0c1ec051fb532cdccafbd1848bd7b658e3cf94c06266a9b2bb7628"))
raise unless a==b
sources=a.each_with_index.map do |x,i|
  key,provider=JSON.parse(x.fetch("key"))
  file,owner,side,name=JSON.parse(key)
  {id:i,owner:,side:,name:,provider:,file:,types:x.fetch("branches"),access:x.fetch("visibility")}
end
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
all=[]
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  src=File.read(path)
  edits=[]
  RBS::Parser.parse_signature(src).last.grep(RBS::AST::Declarations::Interface).each do |d|
    k=d.name.to_s
    next unless k.match?(/::_(Record|Shared)$/)
    owner=k.delete_prefix("::").sub(/::_[^:]+$/,"")
    hosts=if k.end_with?("::_Shared")
      hs=paths.select{|_,p|p.include?(owner)}.keys.sort
      annotation=d.annotations.map(&:string).grep(/^implemented_by: /)
      raise k unless annotation==["implemented_by: "+hs.map{|h|"::"+h}.join(", ")]
      hs
    else
      [owner]
    end
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      name=m.name.to_s
      candidates=sources.select{|x|x[:name]==name}
      links=hosts.map do |host|
        chain=paths.fetch(host,[]).map do |origin|
          hits=ns.fetch(origin)["defined_methods"].select{|x|!x["singleton"] && x["name"]==name}
          raise if hits.size>1
          {origin:"::"+origin,access:hits.first&.fetch("visibility")||""}
        end
        selected=chain.find{|x|!x[:access].empty?}
        hits=candidates.select{|x|x[:side]=="false" && x[:owner]==selected&.fetch(:origin) && selected[:access]=="public" && x[:access]=="public"}
        raise if hits.size>1
        {host:"::"+host,chain:,source:hits.first&.fetch(:id)}
      end
      before=branches(m)
      origin=links.filter_map{|r|sources.fetch(r[:source]) if r[:source]}
      complete=!hosts.empty? && origin.size==hosts.size
      sigs=origin.map{|r|r[:types]}.uniq
      status=if candidates.empty? then "other"
             elsif !complete then "missing"
             elsif sigs.size!=1 then "different"
             elsif before==sigs.first then origin.any?{|r|r[:provider]==k} ? "primary" : "copy"
             elsif before.one? && sigs.first.one? && before.first.end_with?(" -> untyped") && !sigs.first.first.end_with?(" -> untyped")
               loc=m.overloads.first.method_type.location
               edits<<[loc.start_pos,loc.end_pos,sigs.first.first]
               "derive"
             else "open"
             end
      all<<{iface:k,name:,hosts:links,before:,status:,file:path.delete_prefix(out+"/sig/")}
    end
  end
  edits.sort.reverse_each{|i,j,s|src[i...j]=s}
  File.write(path,src) unless edits.empty?
end
p all.map{|x|x[:status]}.tally
p all.select{|x|x[:status]=="derive"}.map{|x|x.values_at(:iface,:name)}
File.write("#{out}/origins.json",JSON.generate({sources:,all:}))
