require_relative "reader_inventory"
app,out=ARGV
raise unless Bridge133.sha("#{out}/fields.json")=="0cc693ec87d17e3b8c88e3d4d87ac9f5b93378439829e469a56857c2275e282e"
fields=JSON.load_file("#{out}/fields.json")
defs=ReaderInventory.sources(app)
# Closed-writer alternative. Require all syntactic sends for these names
# across the entire app directory to have a recognized receiver and RHS.
wanted=%w[klass= generation_attempts= id= previewing=]
hits=[]
JSON.load_file("#{out}/lobsters.json").each do |path,digest,_|
  file="#{app}/#{path}"
  raise unless Bridge133.sha(file)==digest
  Prism.parse_file(file).value.breadth_first_search do |n|
    name=if n.respond_to?(:write_name)
           n.write_name.to_s
         elsif n.respond_to?(:name)
           n.name.to_s
         end
    next false unless wanted.include?(name)
    raise unless Prism::CallNode===n || Prism::CallOperatorWriteNode===n
    hits<<[path,n,name.delete_suffix("=")]
    false
  end
end
hits.each do |path,n,name|
  methods=defs.select{|d|d[:path]==path && d[:node].location.start_line<=n.location.start_line &&
    n.location.end_line<=d[:node].location.end_line}
  raise n.slice unless methods.one?
  d=methods.first
  owner,side,method=d[:key]
  raise unless side=="instance"
  init=false
  i=nil
  if name=="previewing"
    owner={"comment.previewing = true"=>"::Comment","@story.previewing = true"=>"::Story"}.fetch(n.slice)
    kind="true"
  else
    raise unless %w[::ShortId ::ShortId::CandidateId].include?(owner) && Prism::SelfNode===n.receiver
    init=method=="initialize" && d[:node].body.body.any?{|stmt|stmt.location.start_offset==n.location.start_offset && stmt.slice==n.slice}
    case n.slice
    when "self.klass = klass"
      raise unless init && d[:signature]==[["req","klass"]]
      i=d[:slots].first[:index]
      kind="classInput"
    when "self.id = generate_id"
      target=defs.find{|x|x[:key]==[owner,"instance","generate_id"]}
      i=target[:slots].last[:index]
      kind="call"
    when "self.generation_attempts = 0"
      kind="integer"
    when "self.generation_attempts += 1"
      kind="inc"
    else raise n.slice
    end
  end
  f=fields.find{|x|x.values_at("owner","name","macro")==[owner,name,"attr_accessor"]}
  raise unless f
  f["writes"]<<{kind:,index:i,init:,path:,line:n.location.start_line,method:,rhs:n.slice}
end
raise unless hits.size==7
p hits.map{|_,n,_|n.slice}
File.write("#{out}/closed.json",JSON.generate(fields))
