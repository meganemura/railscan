require "digest"
require "json"
require "open3"
require "rbs"
app,sig,out=ARGV
raise unless Digest::SHA256.file("#{app}/app/controllers/oauth/authorizations_controller.rb").hexdigest=="9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d"
raw=File.read("#{sig}/oauth/authorizations_controller.rbs")
raise unless Digest::SHA256.hexdigest(raw)=="d04b89dc52d5acbe0dff781db20d6d6eaeef8b69b339d5187cd384437ad69373"
def returns(raw)
  ms=RBS::Parser.parse_signature(raw).last.first.members.grep(RBS::AST::Members::MethodDefinition)
  %i[redirect_to_client refuse_authorization_request validate_authorization_request].map do |name|
    hits=ms.select{|m|m.name==name}
    raise unless hits.one? && hits.first.overloads.one?
    hits.first.overloads.first.method_type.type.return_type
  end
end
def tags(raw)
  returns(raw).map{|t| (RBS::Types::Union===t ? t.types : [t]).map(&:to_s)}
end
loc=returns(raw).first.location
updated=raw.dup
updated[loc.start_pos...loc.end_pos]="(::Integer | ::String)"
File.write(out+".rbs",updated)
old=tags(raw)
fresh=tags(File.read(out+".rbs"))
raise unless fresh.drop(1)==old.drop(1)
c={status:%w[::Integer ::String],render:["::String"],scope:["::String"]}
tests=[[c,old],[c,fresh],[c.merge(status:["::Object"]),fresh],[c.merge(render:["nil"]),fresh],[c.merge(scope:["bool"]),fresh]]
File.write(out,JSON.generate(tests))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/RedirectUnion.lean",out)
raise log unless ok.success?
results=JSON.parse(log.lines.last)
raise unless results==[[false,true,true],[true,true,true],[false,false,false],[true,false,true],[true,true,false]]
p results
