require "sigfactory"
require "json"
require "digest"
path,base,input,out=ARGV
raise unless Digest::SHA256.file(input).hexdigest=="d2cdaf9af3e1474e6e69f5da6f27dd385754bd23957411a3c1935e4e532ada73"
module BodyEdge
  TARGETS={}
  SEEN=[]
  def synthesize(node,hint:nil,condition:false)
    if node.type==:ivar
      loc=node.location.expression
      key=[Digest::SHA256.hexdigest(loc.source_buffer.source),loc.begin_pos,loc.source]
      if ty=TARGETS[key]
        SEEN<<key
        return add_typing(node,type:checker.factory.type(RBS::Parser.parse_type(ty)))
      end
    end
    super
  end
end
JSON.parse(File.read(input)).fetch("rows").each do |r|
  var,ty=r["at_body"]
  next unless r["first"] && r["route_count"]>0 && %w[::Book ::Oauth::Client].include?(ty)
  src=File.read(path+"/"+r.fetch("file"))
  pos=src.byteslice(0,r["first"]).length
  raise unless src[pos,var.length]==var
  BodyEdge::TARGETS[[Digest::SHA256.hexdigest(src),pos,var]]=ty
end
raise unless BodyEdge::TARGETS.size==5
Steep::TypeConstruction.prepend(BodyEdge)
files=JSON.parse(File.read(base))["files"].select{|f|f["kind"]=="ruby"}.map{|f|f["path"]}
project=Sigfactory::Project.new(path)
rows=project.call_files(files)
raise BodyEdge::SEEN.size.inspect unless BodyEdge::SEEN.uniq.sort==BodyEdge::TARGETS.keys.sort
File.write(out,JSON.generate(files:rows,failed:project.failed))
