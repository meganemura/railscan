# Static Concern projection. Unqualified module lookup, lack of overrides,
# and ActiveSupport::Concern's extension protocol are assumptions.
require "prism"
require "rbs"
require "json"
require "digest"
require "open3"
root,out=ARGV
sig=File.read("#{out}/candidate.rbs")
modules=RBS::Parser.parse_signature(sig).last.grep(RBS::AST::Declarations::Module)
  .group_by { _1.name.to_s }
bindings={}
%w[Book Leaf Page Section Picture Oauth::AccessToken Oauth::AuthorizationCode Oauth::DeviceGrant Oauth::RefreshToken].each do |name|
  path="app/models/"+name.gsub("::","/").gsub(/([a-z])([A-Z])/,'\1_\2').downcase+".rb"
  source=File.binread("#{root}/#{path}")
  ast=Prism.parse(source)
  raise unless ast.success?
  klass=ast.value.statements.body.first
  raise unless Prism::ClassNode===klass && klass.constant_path.slice==name
  klass.body.body.grep(Prism::CallNode).each do |call|
    next unless call.name==:include && !call.receiver
    call.arguments.arguments.each do |arg|
      next unless Prism::ConstantReadNode===arg || Prism::ConstantPathNode===arg
      owner={"Oauth::Scoped"=>"Oauth::Scoped","Accessable"=>"Book::Accessable","Searchable"=>"Leaf::Searchable","Leafable"=>"Leafable"}[arg.slice]
      next unless owner
      target="::#{owner}::ClassMethods"
      next unless modules.key?(target)
      host="::#{name}"
      raise if bindings.key?(host)
      methods=modules.fetch(target).flat_map(&:members)
      raise unless methods.all? { _1.kind==:instance }
      bindings[host]={host:host,sourceModule:"::#{owner}",path:path,offset:call.location.start_offset,
        sha:Digest::SHA256.hexdigest(source),methods:methods.map { [_1.name,_1.visibility||:public] }}
    end
  end
end
edges=bindings.values.map { "class #{_1[:host]}\n  extend #{_1[:sourceModule]}::ClassMethods\nend\n" }.join
File.write("#{out}/hosts.rbs",edges)
decoded=RBS::Parser.parse_signature(File.read("#{out}/hosts.rbs")).last.map do |d|
  raise unless d.members.one? && RBS::AST::Members::Extend===d.members.first
  [d.name.to_s,d.members.first.name.to_s]
end
raise unless decoded.map(&:first)==bindings.keys
rows=decoded.map { |host,target| bindings.fetch(host).merge(owner:host,decoded:target) }
raise unless modules.keys.grep(/::ClassMethods$/).sort==decoded.map(&:last).uniq.sort
cases=[rows]+rows.each_index.map { |i| rows.map.with_index { |r,j| i==j ? r.merge(decoded:"::Wrong") : r } }
cases+=rows.each_index.map { |i| rows.map.with_index { |r,j| i==j ? r.merge(host:"::Wrong") : r } }
file="#{out}/hosts.json"
File.write(file,JSON.pretty_generate(cases))
log,status=Open3.capture2e("lean","--run","#{__dir__}/WBHost.lean",file)
raise log unless status.success? && JSON.parse(log.lines.last)==[true]+[false]*(2*rows.size)
p [rows.length,rows.sum { _1[:methods].size }]
