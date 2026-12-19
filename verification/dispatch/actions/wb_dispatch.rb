require "prism"
require "json"
require "digest"
root,full,out=ARGV
facts=JSON.parse(File.read(full+"/facts.json"))
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files=facts["inputs"]["files"].select { |p,_| p.start_with?("app/models/") && p.end_with?(".rb") }
mods={}
classes={}
def scope(node,prefix,mods,classes,path)
  case node
  when Prism::ClassNode,Prism::ModuleNode
    name=[prefix,node.constant_path.slice].compact.join("::")
    (Prism::ClassNode===node ? classes : mods)[name]=[node,path]
    node.body&.body&.each { scope(_1,name,mods,classes,path) }
  when Prism::StatementsNode
    node.body.each { scope(_1,prefix,mods,classes,path) }
  end
end
files.each do |path,sha|
  src=File.read("#{root}/#{path}")
  raise path unless Digest::SHA256.hexdigest(src)==sha
  tree=Prism.parse(src)
  raise unless tree.success?
  scope(tree.value.statements,nil,mods,classes,path)
end
concerns=mods.select { |_,(n,_)| n.body&.body&.any? { _1.slice=="extend ActiveSupport::Concern" } }
def calls(n,blocked=false,&b)
  return if !n || Prism::DefNode===n
  yield n,blocked if Prism::CallNode===n
  n.compact_child_nodes.each { calls(_1,blocked || Prism::BlockNode===n,&b) }
end
rows=[]
orders=[]
facts["models"].each do |m|
  host=m["name"]
  cl,path=classes[host]
  next unless cl
  ops=cl.body.body.grep(Prism::CallNode).select { [:include,:prepend].include?(_1.name) }
  next if ops.empty?
  pre=[]; inc=[]
  ops.each do |op|
    names=op.arguments.arguments.map do |arg|
      [host+"::"+arg.slice,arg.slice].find { mods.key?(_1) } || raise(arg.slice)
    end
    (op.name==:prepend ? pre : inc).unshift(*names)
  end
  sig=File.read(full+"/sig/sigfactory/"+path.delete_prefix("app/models/").sub(/\.rb$/,".rbs"))
  mix=sig.split(/^end$/).first.scan(/^  (include|extend|prepend) ::([\w:]+)/)
  [false,true].each do |single|
    transform=lambda { |a| single ? a.map { _1+"::ClassMethods" }.select { |s| mix.include?(["extend",s]) } : a }
    chain=transform.call(pre)+[host]+transform.call(inc)
    expected=mix.select { |kind,k| (single ? kind=="extend" : kind=="include") && mods.key?(k.delete_suffix("::ClassMethods")) }.map(&:last)
    ok=pre.empty? && expected==transform.call(inc).reverse
    orders << {host:,single:,chain:,mix:,ok:}
    (pre+inc).each do |base|
      mod,source=concerns[base]
      next unless mod
      owner=single ? base+"::ClassMethods" : base
      body=single ? mod.body.body.grep(Prism::CallNode).select { _1.name==:class_methods }.flat_map { _1.block.body.body } : mod.body.body
      body.grep(Prism::DefNode).reject(&:receiver).each do |fn|
        name=fn.name.to_s
        observed=single && m["class_method_owners"][name]
        hold=[]
        hold << "order" unless ok && chain.include?(owner)
        hold << "owner conflict" if observed && observed!= {"owner"=>owner,"singleton"=>false}
        hold << "owner missing" if single && !observed
        hold << "host override" if cl.body.body.grep(Prism::DefNode).any? { _1.name==fn.name && !!_1.receiver==single }
        edges=[]
        calls(fn.body) do |call,block|
          recv=call.receiver&.slice
          target=case recv
          when nil,"self" then single
          when "self.class" then true unless single
          when host then true
          end
          edges << {site:[source,call.location.start_line,call.location.start_column,call.name],recv:,target:,block:}
        end
        rows << {host:,single:,owner:,name:,source:,line:fn.location.start_line,observed:,hold:,edges:,ids:[files[path],files[source],Digest::SHA256.hexdigest(sig),host+":lookup",owner+":epoch"]}
      end
    end
  end
end
index=rows.group_by { _1.values_at(:host,:single,:name) }
rows.each do |r|
  r[:edges].each do |e|
    candidates=e[:target].nil? ? [] : index.fetch([r[:host],e[:target],e[:site].last.to_s],[])
    e[:candidates]=candidates.map { _1[:owner] }
    e[:hold]=r[:hold].dup
    e[:hold] << "block self" if e[:block]
    e[:hold] << "open receiver or outside concern" if candidates.empty?
    e[:hold] << "multiple" if candidates.size>1
    e[:hold].concat(candidates.flat_map { _1[:hold] })
    e[:ids]=candidates.flat_map { _1[:ids] }
  end
end
edges=rows.flat_map { _1[:edges] }
p [files.size,concerns.size,orders.reject { _1[:ok] }.map { _1[:host] },rows.size,rows.group_by { _1[:single] }.transform_values(&:size),rows.flat_map { _1[:hold] }.tally,edges.size,edges.count { _1[:hold].empty? }]
File.write(out,JSON.pretty_generate({boot:,orders:,rows:,slots:286,verified:false,rename:false,assumes:["source and generated mixins agree, no external override, alias, dynamic redefinition or missing earlier owner; instance owner conditional only"]}))
