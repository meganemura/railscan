require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="3271ffe9d46663775369170de75f651501c59400754a7d1d93201e6f2f7174cb"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="4409087eeaf77ff2904697dc7fa1f451e80f3835e279021734b49abec1410874"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
s="::String"
n="nil"
opt="::String | nil"
err="::ActiveModel::Error"
org="::Origin"
app="::MastodonApp"
laws={
  "dispatch"=>"pinned source, ordinary input shapes and calls, no extra nonlocal exits",
  "render"=>"default redirect returns Integer, nonstreaming template returns String",
  "save"=>"save! returns true on success, rethrow never returns",
  "email"=>"ordinary string address, module_function copy same body, delivery assignment returns false",
  "origin"=>"find_by may miss, find_or_create_by returns an Origin even when not persisted",
  "text"=>"URI/string manipulation, ordinary Rails model lookup and construction",
  "error"=>"non-strict errors.add returns ActiveModel::Error",
  "json"=>"successful external object has string access_token and username",
  "sponge"=>"ordinary fetch result HTTPSuccess or nil",
  "image"=>"ordinary Vips PNG buffer is String, normal body bytes, nil on rescued Vips error",
  "html"=>"ordinary metadata text or missing attribute",
  "file"=>"normal rename returns zero, prior Pathname on research branch"
}
raise unless (cut-laws.keys).empty?
spec={
  120=>[[],["::Integer"],%w[render]],157=>[[],["::Integer"],%w[render]],
  173=>[[],["true"],%w[save]],457=>[[],["false",n],%w[email]],
  576=>[[s],["true","false"],%w[email]],589=>[[opt],[org,n],%w[origin]],
  701=>[[s],[s],%w[text]],703=>[[],[err],%w[error save sponge]],
  705=>[[opt],["[ nil, nil ]"],%w[error json sponge]],707=>[[opt],["true","false"],%w[error sponge]],
  709=>[[opt],[app],%w[text]],711=>[[opt],[s,n],%w[text]],
  980=>[[opt],["0",n],%w[file image sponge html]],982=>[[s],[s,n],%w[html sponge]],
  984=>[[s],[s,n],%w[image sponge]],986=>[[s],[s],%w[image]],988=>[[s],["::Net::HTTPSuccess",n],%w[sponge]]
}
plans=spec.map do |id,(args,normal,deps)|
  body=defs.fetch(id)[:node].body
  handlers=[]
  sites=[]
  if Prism::BeginNode===body
    raise if body.ensure_clause || body.else_clause
    c=body.rescue_clause
    while c
      last=c.statements.body.last
      handlers << (case last
      when Prism::NilNode then [n]
      when Prism::FalseNode then ["false"]
      when Prism::CallNode
        case last.name
        when :add
          raise unless last.receiver.slice=="errors"
          [err]
        when :render then [s]
        when :find_by then [org,n]
        else raise last.slice
        end
      else raise last.slice
      end)
      sites << [c.exceptions.map(&:slice),last.location.start_offset,last.slice]
      c=c.subsequent
    end
    body=body.statements
  end
  guards=[]
  scan=lambda do |node|
    if Prism::ReturnNode===node
      guards << {nil=>n,"nil"=>n,"true"=>"true","false"=>"false","save!"=>"true",
                 "url"=>s,"existing"=>app,'[tok, js["username"]]'=>"[ ::String, ::String ]"}.fetch(node.arguments&.slice)
    end
    raise if Prism::EnsureNode===node || Prism::RetryNode===node
    node.compact_child_nodes.each { scan.call(_1) }
  end
  scan.call(body)
  {id:id,args:args,deps:deps+["dispatch"],handlers:handlers,normal:normal,guards:guards,
   sites:sites,tail:body.body.last.slice,source:defs.fetch(id)[:body]}
end
Dir.mkdir(out)
rule="#{__dir__}/RescueFlow.lean"
file="#{out}/rescue.json"
File.write(file,JSON.generate(plans.map { _1.slice(:normal,:guards,:handlers) }))
log,ok=Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
bounds=JSON.parse(log.lines.last)
raise unless bounds.size==plans.size
text=File.read("#{prior}/candidate.rbs")
plans.zip(bounds).each do |p,ts|
  next unless (p[:deps]&cut).empty?
  r=defs.fetch(p[:id])
  owner,side,name=r[:key]
  raise unless r[:signature].map(&:first)==["req"]*p[:args].size
  ret=ts.join(" | ")
  p[:result]=ret
  r[:slots].zip(p[:args]+[ret]).each do |slot,t|
    i=slot[:index]
    raise if a[i].last
    a[i][1]=t
  end
  text << "#{p[:id]==576 ? "module" : "class"} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{p[:args].join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/rescue_plans.json",JSON.pretty_generate({plans:plans,laws:laws,log:log,rule:Bridge133.sha(rule),cut:cut,verified:[]}))
p a.count(&:last)
