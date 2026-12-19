require "prism"
require "json"
require "digest"
require "action_controller"
require "action_dispatch"
require "rbs"
dir=ARGV.fetch(0)
root="verification/targets/lobsters"
def pin(path,sha)
  src=File.read(path)
  raise path unless Digest::SHA256.hexdigest(src)==sha
  src
end
lock=pin("#{root}/Gemfile.lock","ada271e42a3f578e26c4efcb009f0a6f2ce2d4f5a0b2839739d30840a38b6ba8")
raise unless lock.include?("    actionpack (8.1.4.1)") && Gem.loaded_specs.fetch("actionpack").version.to_s=="8.1.4.1"
base=ActionDispatch::Request
src=base.public_instance_method(:xml_http_request?)
dst=base.public_instance_method(:xhr?)
path,line=src.source_location
source=pin(path,"c0d20583a279b6c95aa011e0dab84125c498fe9b57b2745dffc9bf622f9c672c")
raise unless line==305 && source.lines[307].strip=="alias :xhr? :xml_http_request?" &&
  src==dst && dst.owner==base && dst.original_name==:xml_http_request? && dst.arity==0
variants=[base,
  Class.new(base){def xml_http_request?; "changed"; end},
  Class.new(base){def xhr?; "changed"; end},
  Class.new(base){def xml_http_request?; "changed"; end; alias xhr? xml_http_request?}]
tables=variants.map do |klass|
  methods=%i[xml_http_request? xhr?].map{|k|klass.public_instance_method(k)}
  ids=methods.map{|m|m==src ? 1 : 2}
  [nil,"XMLHttpRequest","other"].each do |header|
    env=header ? {"HTTP_X_REQUESTED_WITH"=>header} : {}
    request=klass.new(env)
    methods.zip(ids).each{|m,id|raise unless m.bind_call(request)==(id==1 ? header=="XMLHttpRequest" : "changed")}
  end
  ids
end
def walk(n,owner=nil,method=nil,&block)
  owner=n.constant_path.slice if Prism::ClassNode===n
  method=n.name.to_s if Prism::DefNode===n
  yield n,owner,method
  n.compact_child_nodes.each{|c|walk(c,owner,method,&block)}
end
sites=[]
parents={}
JSON.parse(pin("#{dir}/lobsters.json","e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4")).each do |file,sha,_|
  tree=Prism.parse(pin("#{root}/#{file}",sha))
  raise file unless tree.success?
  walk(tree.value) do |n,owner,method|
    if Prism::ClassNode===n && n.superclass && file.start_with?("app/controllers/")
      raise owner if parents.key?(owner)
      parents[owner]=n.superclass.slice
    end
    next unless Prism::CallNode===n && n.name==:xhr?
    raise file unless method && n.slice=="request.xhr?" && Prism::CallNode===n.receiver && !n.receiver.receiver
    sites<<{owner:,method:,file:,sha:,offset:n.location.start_offset,line:n.location.start_line}
  end
end
raise sites.inspect unless sites.size==10
sites.each do |s|
  k=s[:owner]
  chain=[]
  until k=="ActionController::Base"
    raise if chain.include?(k)
    chain<<k
    k=parents.fetch(k)
  end
  s[:chain]=chain
end
p tables
p sites.map{|s|s.values_at(:owner,:method)}.tally
File.write("#{dir}/xhr.json",JSON.generate({tables:,sites:}))
