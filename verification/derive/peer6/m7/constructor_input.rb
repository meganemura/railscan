require_relative "forward_catalog"
facts,contracts,base,out=ARGV
models=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["models"]
cs=JSON.parse(pin(contracts,"9dda6ddfa8c64958a7b84f6426ab83e2ce205421a15ab007cb70b044c46a01dc")).first(107)
b,map=builder(base)
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{base}/certificate.json",out)
schemas={}
todo=cs.filter_map do |c|
  next unless c.fetch("blockArgs")
  owner=c.fetch("domain").first
  schema,writers=schemas[owner]||=begin
    d=b.build_instance(map.fetch(owner))
    attrs=models.find{|m|"::"+m["name"]==owner}.fetch("attributes")
    db=[]
    ws=[]
    attrs.each do |a|
      key=a.fetch("name")
      next unless key.match?(/\A[a-z_][a-z_0-9]*\z/) && a["writes"]
      ty=RBS::Parser.parse_type(a["writes"])
      next if ty.to_s.include?("untyped")
      db<<{key:key,ty:ty.to_s}
      writer=d.methods[(key+"=").to_sym]
      next unless writer && writer.accessibility==:public && writer.method_types.one?
      fn=writer.method_types.first.type
      next unless fn.required_positionals.one? && fn.required_keywords.empty?
      actual=fn.required_positionals.first.type
      actual=actual.type if RBS::Types::Optional===actual && a["null"]
      ws<<{key:key,ty:actual.to_s}
    end
    [db,ws]
  end
  model=models.find{|m|"::"+m["name"]==owner}
  keys=Array(model.fetch("primary_key"))+%w[type created_at updated_at]
  model.fetch("associations").each do |a|
    next unless a["macro"]=="belongs_to"
    keys.concat(Array(a.fetch("foreign_key")))
    keys<<"#{a["name"]}_type"
  end
  keys.uniq!
  shared=(schema & writers).reject{|x|keys.include?(x[:key])}
  raise owner if shared.empty?
  r=c["key"]
  d=b.build_instance(map.fetch("::"+r["owner"]))
  m=d.methods.fetch(r["label"].to_sym)
  raise unless m.defs.one? && m.method_types.map(&:to_s)==r["types"]
  loc=m.defs.first.member.location
  file=loc.buffer.name.to_s.sub(base+"/",out+"/")
  record="{ "+shared.map{|x|"?#{x[:key]}: #{x[:ty]}"}.join(", ")+" }"
  before=loc.source
  after=before.sub("(?untyped attributes)","(?#{record} attributes)")
  text=File.read(file)
  raise before unless before!=after && text.scan(before).one? && text.sub!(before,after)
  File.write(file,text)
  {contract:c,owner:owner,schema:schema,writers:writers,protectedKeys:keys}
end
b,map=builder(out)
todo.each do |e|
  r=e[:contract]["key"]
  m=b.build_instance(map.fetch("::"+r["owner"])).methods.fetch(r["label"].to_sym)
  raise unless m.accessibility==:public && m.defined_in.to_s==r["origin"] && m.method_types.one?
  mt=m.method_types.first
  record=mt.type.optional_positionals.fetch(0).type
  raise unless RBS::Types::Record===record && record.fields.empty?
  raise mt.to_s unless mt.to_s.sub(record.to_s,"untyped")==r["types"].first
  raise unless mt.block && !mt.block.required && mt.block.type.required_positionals.map{|v|v.type.to_s}==e[:contract]["blockArgs"]
  raise unless [mt.type.return_type.to_s]==e[:contract]["result"]
  e[:decoded]=record.optional_fields.map{|k,v|{key:k.to_s,ty:v.to_s}}
  raise unless e[:decoded]==(e[:schema]&e[:writers]).reject{|x|e[:protectedKeys].include?(x[:key])}
end
bad=todo.flat_map{|e|[e.merge(writers:[]),e.merge(schema:[]),e.merge(protectedKeys:[e[:decoded].first[:key]]),e.merge(decoded:e[:decoded]*2)]}
file="#{out}/evidence.json"
File.write(file,JSON.generate(todo+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(base)},"lean","--run","#{__dir__}/ConstructorInput.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*105+[false]*420
p [todo.size,schemas.size,todo.uniq{|e|e[:owner]}.sum{|e|e[:decoded].size},todo.sum{|e|e[:decoded].size}]
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
