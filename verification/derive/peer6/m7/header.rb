require "digest"
require "json"
require "prism"
require "rbs"
dir,out=ARGV
Dir.mkdir(out)
src,const=%w[request constants].zip(%w[9241af9b98246fea255b2be54b31a0c8efa5d2a28b26e57dc1c85ba1c9e79658 08123d97e80763288c886c58f7051864855a6f7484d01c9f61e1c35cbc67a965]).map do |name,sha|
  data=File.read("#{dir}/#{name}.rb")
  raise unless Digest::SHA256.hexdigest(data)==sha
  data
end
ast=Prism.parse(src)
raise unless ast.success?
def named(node,name)
  a=(Prism::ProgramNode===node ? node.statements : node.body).body.select{|n|n.respond_to?(:name) && n.name.to_s==name}
  raise name unless a.one?
  a.first
end
req=named(named(ast.value,"Rack"),"Request")
helpers=named(req,"Helpers")
raise unless named(named(req,"Env"),"get_header").body.slice=="@env[name]"
rows={}
helpers.body.body.grep(Prism::DefNode).each do |n|
  next if n.parameters || n.receiver
  body=n.body&.slice
  tag=case body
  when "get_header(REQUEST_METHOD)"
    raise unless const.match?(/^  REQUEST_METHOD + = 'REQUEST_METHOD'$/)
    ["::String","lookup","REQUEST_METHOD"]
  when /\Aget_header\('(HTTP_USER_AGENT|HTTP_REFERER)'\)\z/
    ["::String?","lookup",$1]
  when /\Arequest_method == ([A-Z]+)\z/
    key=$1
    raise unless const.match?(/^  #{key} += '#{key}'$/)
    ["bool","verb","request_method",key]
  when 'hostport = host_with_port || host_with_port(server_authority)'+"\n        "+'"#{scheme}://#{hostport}"'
    ["::String","interp","stable pieces and prefix without early return"]
  end
  next unless tag
  raise if rows.key?(n.name)
  rows[n.name]=[n.location.start_line,body,*tag]
end
raise rows.keys.inspect unless rows.size==14 && rows.key?(:request_method)
File.write("#{out}/edges.json",JSON.pretty_generate(rows))
[[],["REQUEST_METHOD"],["HTTP_USER_AGENT","HTTP_REFERER"],["REQUEST_METHOD","HTTP_USER_AGENT","HTTP_REFERER"]].each_with_index do |cut,i|
  active=rows.reject{|_,r|cut.include?(r[4]) || (r[3]=="verb" && cut.include?("REQUEST_METHOD"))}
  path="#{out}/#{i}.rbs"
  File.write(path,"module ::Rack::Request::Helpers\n"+active.map{|k,r|"  def #{k}: () -> #{r[2]}\n"}.join+"end\n")
  decl,=RBS::Parser.parse_signature(File.read(path)).last
  raise unless decl.name.to_s=="::Rack::Request::Helpers" && decl.members.size==active.size
  got=decl.members.map do |m|
    raise unless m.kind==:instance && m.overloads.size==1
    [m.name,m.overloads.first.method_type.to_s]
  end
  raise unless got==active.map{|k,r|[k,"() -> #{r[2]}"]}
  data=got.map{|k,t|r=active.fetch(k); {rule:r[3],key:{"verb"=>"REQUEST_METHOD","interp"=>""}.fetch(r[3],r[4]),ty:t.delete_prefix("() -> ")}}
  File.write("#{out}/#{i}.json",JSON.generate(data))
  p [i,got.size]
end
