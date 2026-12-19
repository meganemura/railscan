require_relative "reader_source"
require "json"
require "prism"
app,phase,plans=ARGV
raise unless Digest::SHA256.file(phase).hexdigest=="f5b09ff5b7401c4778dfb89f8b0fefbb901436d2042e4b875942f79aa7664cb2" && Digest::SHA256.file(plans).hexdigest=="8fb35e9e746760f76be89b923a3255346526de826f631697b61bcc85b51571ec"
rows=JSON.load_file(phase)
args={"::EmbedProvider"=>[[],{name:"example",hosts:["A"],path_prefix:"/"}],
      "::Oauth::ClientMetadataDocument"=>[["example"],{}],
      "::Oauth::Error"=>[[:example],{}],"::QrCodeLink"=>[["example"],{}]}
counts=Hash.new(0)
JSON.load_file(plans).each do |plan|
  owner=plan.fetch("owner")
  row=rows.find{|x|x["owner"]==owner}
  k=Prism.parse(reader_source(app,row)).value.statements.body.grep(Prism::ClassNode).first
  defs=k.body.body.grep(Prism::DefNode)
  init=defs.find{|x|x.name==:initialize}
  body=init.body.body
  raise unless body.size==plan["ops"].size
  fields=plan.fetch("fields")
  pos,kw=args.fetch(owner)
  (0..body.size).each do |i|
    sample=Class.new(owner=="::Oauth::Error" ? StandardError : Object)
    sample.attr_reader(*fields.map{|f|f["name"]})
    if owner=="::EmbedProvider"
      sample.class_eval(k.body.body.grep(Prism::ConstantWriteNode).find{|x|x.name==:PERMITTED_ATTRIBUTES}.slice)
      sample.class_eval(defs.find{|x|x.name==:normalize_host}.slice)
    end
    seen=[]
    sample.define_method(:observe_fields){fields.each{|f|seen<<public_send(f.fetch("name"))}}
    lines=body.map(&:slice).insert(i,"observe_fields")
    sample.class_eval("def initialize(#{init.parameters.slice})\n#{lines.join("\n")}\nend")
    sample.new(*pos,**kw)
    fields.zip(seen).each do |f,v|
      assigned=plan["ops"].take(i).any?{|o|o["name"]==f["name"]}
      expected=assigned && f["name"]!="description"
      raise [owner,i,f,v].inspect unless expected==!v.nil?
      counts[f["nullable"] || !v.nil?]+=1
    end
  end
end
raise counts.inspect unless counts=={true=>19,false=>13}
p counts
