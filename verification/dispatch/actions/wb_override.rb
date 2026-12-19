require "prism"
require "rbs"
require "json"
require "digest"
require "fileutils"
root,full,index,prior,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
files=facts["inputs"]["files"]
models=facts["models"].to_h { [_1["name"],_1] }
defs={}
ledger["orders"].reject { _1["single"] }.each do |order|
  host=order["host"]
  file=models.fetch(host)["path"]
  src=File.read("#{root}/#{file}")
  raise unless Digest::SHA256.hexdigest(src)==files.fetch(file)
  cl=Prism.parse(src).value.statements.body.find { Prism::ClassNode===_1 && _1.constant_path.slice==host }
  defs[host]=cl.body.body.grep(Prism::DefNode).reject(&:receiver).group_by { _1.name.to_s }
end
answers=ledger["rows"].reject { _1["single"] }.map do |row|
  host,name,owner=row.values_at("host","name","owner")
  methods=defs.fetch(host).fetch(name,[])
  hold=row["hold"].dup
  hold.delete("host override") if methods.size==1
  hold << "ambiguous" if methods.size>1
  {host:,name:,owner:,first:methods.empty? ? owner : host,hold:,line:methods.first&.location&.start_line || row["line"],
   ids:row["ids"]+[files.fetch(models.fetch(host)["path"]),host+"#"+name]}
end
plans=[]
# Inspect each concrete implementation before joining a nil default with overrides.
answers.group_by { _1.values_at(:owner,:name) }.each do |(owner,name),group|
  next unless group.any? { _1[:first]!=owner } && group.all? { _1[:hold].empty? }
  row=ledger["rows"].find { _1["owner"]==owner && _1["name"]==name }
  file=row["source"]
  src=File.read("#{root}/#{file}")
  raise unless Digest::SHA256.hexdigest(src)==files.fetch(file)
  mod=Prism.parse(src).value.statements.body.first
  members=mod.body.body.grep(Prism::DefNode)
  next unless members.any? { _1.name.to_s==name && _1.body.slice=="nil" }
  types=[]
  deps=[]
  group.each do |answer|
    host=answer[:host]
    next if host==owner || answer[:first]==owner
    body=defs[host][name].first.body.slice
    type,ids=case body
    when "body"
      col=models.fetch(host)["attributes"].find { _1["name"]=="body" }
      ["::String?",["column:"+host+"#body"]] if col && col["reads"]=="::String"
    when "ERB::Util.html_escape(plain_text)"
      ["::String",["ERB::Util.html_escape"]]
    when "markdown_source.split.size"
      source=defs[host].fetch("markdown_source").first
      ["::Integer",["String#split","Array#size","to_s"]] if source.body.slice=="body.content.to_s"
    when "text_preview_of(html_preview)","text_preview_of(body.to_s)"
      next if defs[host].key?("text_preview_of")
      helper=members.find { _1.name==:text_preview_of }
      next unless helper&.body&.slice=="ActionText::Content.new(html).to_plain_text.squish.truncate(280)"
      ids=["ActionText::Content#to_plain_text","squish","truncate",host+":lookup"]
      plans << {file:,owner:,name:"text_preview_of",type:"::String",ids:[files[file],*ids.take(3)]}
      ["::String",ids]
    end
    next unless type
    plans << {file:models.fetch(host)["path"],owner:host,name:,type:,ids:answer[:ids]+ids}
    types << type.delete_suffix("?")
    deps.concat(ids)
  end
  next unless types.size==group.count { _1[:first]!=owner } && types.uniq.size==1
  plans << {file:,owner:,name:,type:types.first+"?",ids:(deps+group.flat_map { _1[:ids] }+["closed hosts:"+owner]).uniq}
end
plans.uniq!
active=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }
FileUtils.cp_r(prior,out)
active.each do |p|
  path=out+"/"+p[:file].delete_prefix("app/models/").sub(/\.rb$/,".rbs")
  sig=File.read(path)
  decl=RBS::Parser.parse_signature(sig).last.find { _1.name.to_s=="::"+p[:owner] }
  methods=decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==p[:name] && _1.kind==:instance }
  raise unless methods.size==1 && methods.first.overloads.size==1
  loc=methods.first.overloads.first.method_type.type.return_type.location
  raise unless loc.source=="untyped"
  sig[loc.start_pos...loc.end_pos]=p[:type]
  RBS::Parser.parse_signature(sig)
  File.write(path,sig)
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],answers:,plans:,active:,verified:false,rename:false,assumes:ledger["assumes"]+["all direct overrides enumerated, no hidden includer; ordinary ERB, ActionText and String contracts on normal exit"]}))
p active.map { _1.values_at(:owner,:name,:type) }
