# frozen_string_literal: true
require_relative "reuse_binding"
require_relative "record_reuse_test"

def bind(src,links)
  rows = NormalTailGraph.index(src)
  summaries = rows.values.filter_map { RecordReuse.summary(_1) }
  raise unless summaries.one?
  rows.values.flat_map do |caller|
    ReuseBinding.calls(caller).filter_map do |call|
      target = rows[[call.receiver.name.to_s,:singleton,call.name]] or next
      site = NormalTailGraph.site(caller,call)
      dispatch = {site=>{wrapper:target[:digest],complete:true,dependencies:["exact dispatch to wrapper and helper"]}}
      raise if ReuseBinding.derive(caller,target,call,summaries.first,links,{})
      ReuseBinding.derive(caller,target,call,summaries.first,links,dispatch)
    end
  end
end

src = {"entry"=>ReuseExample::SOURCE,"owner"=>"class Owner; def record = Entry.log(self); end"}
links = {["Owner",:entries]=>{kind: :has_many,target:"Entry",complete:true,dependencies:["boot hypothesis"]}}
raise unless bind(src,links).one? && bind(src,{}).empty?
raise unless bind(src.merge("owner"=>"class Owner; def record(other) = Entry.log(other); end"),links).empty?
raise unless bind(src.merge("owner"=>"class Owner; def record; other.instance_eval { Entry.log(self) }; end; end"),links).empty?
if ARGV.first
  files = Dir["#{ARGV.first}/app/models/**/*.rb"].to_h { |p| [p,File.read(p)] }
  # This is a source hypothesis, not a boot capture.
  possible = {["User",:mod_notes]=>[:has_many,"ModNote"], ["Story",:user]=>[:belongs_to,"User"],
    ["Comment",:user]=>[:belongs_to,"User"]}
  edges = possible.to_h do |(owner,name),(kind,type)|
    path = files.keys.find { |p| File.basename(p) == "#{owner.downcase}.rb" }
    raise unless files.fetch(path).include?("#{kind} :#{name}")
    [[owner,name],{kind:,target:type,complete:true,dependencies:[path,Digest::SHA256.hexdigest(files[path]),"conventional reflection and dispatch assumed"]}]
  end
  result = bind(files,edges)
  p result.map { |row| [row[:key].last,row[:actual],row[:types]] }
  p edges.keys.map { |key| [key,result.size-bind(files,edges.except(key)).size] }
end

def block_caller(files,owner,name,links)
  path,src = files.find { |p,_| File.basename(p) == "#{owner.downcase}.rb" }
  root = Prism.parse(src).value
  calls = []
  root.breadth_first_search do |n|
    calls << n if Prism::CallNode === n && n.block && n.name == name
    false
  end
  rows = NormalTailGraph.index(files)
  template = rows.values.filter_map { RecordReuse.summary(_1) }.first
  calls.flat_map do |call|
    proof = {owner:,source:Digest::SHA256.hexdigest(src),offset:call.location.start_offset,name:,
      complete:true,dependencies:["block runs with the specified model instance as self and exact dispatch"]}
    raise if ReuseBinding.context(owner,path,src,call,proof.merge(complete:false))
    caller = ReuseBinding.context(owner,path,src,call,proof) or next []
    ReuseBinding.calls(caller).filter_map do |node|
      wrapper = rows[[node.receiver.name.to_s,:singleton,node.name]] or next
      site = NormalTailGraph.site(caller,node)
      dispatch = {site=>{wrapper:wrapper[:digest],complete:true,dependencies:["ordinary model helper"]}}
      ReuseBinding.derive(caller,wrapper,node,template,links,dispatch)
    end
  end
end
if ARGV.first
  extra = block_caller(files,"Comment",:validate,edges) + block_caller(files,"Story",:reject!,edges)
  p extra.map { |x| [x[:key].last,x[:block][:name],x[:actual]] }
  raise unless extra.size == 2 && result.size == 4
end
