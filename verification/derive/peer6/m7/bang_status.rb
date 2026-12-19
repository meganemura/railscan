require_relative "mint_replay"
require "fileutils"
require File.expand_path("tmp/r91/tx8/inventory.rb")
app,base,out=ARGV
pins={"account/joinable"=>"7644e89038acc1d83a396a0aad92aae35a9487a34f7fd1bc0dfcc07b0089e67a",
      "oauth/client"=>"7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890"}
rows=JSON.parse(pin("#{base}/decoded.json","88a6ce7583ec82612c34ceb0a687b9160369cd5a6746dc9df1bd7de248cd5d3a"))
expected,actual=JSON.parse(pin("#{base}/certificate.json","78e97558d55ffd3b5377c0c44b27b58382e0e2d75b8bc531ee2564a12e6075f5"))
raise unless expected==actual
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
rules={}
[8,532,551].each do |id|
  r=rows.fetch(id-2)
  path=r["path"]
  stem=path.delete_suffix(".rbs")
  owner,single,name,slot=r.fetch("key")
  raise unless [single,slot,r["type"]]==["false","return","true"]
  raw=pin("#{app}/app/models/#{stem}.rb",pins.fetch(stem))
  hits=[]
  Inventory.walk(Prism.parse(raw).value) do |d,o,s|
    next unless o==owner.delete_prefix("::") && !s && d.name.to_s==name
    raise unless d.body.body.one?
    call=d.body.body.first
    raise unless Prism::CallNode===call && call.name==:update! && !call.receiver && !call.block
    hits<<call.location.start_line
  end
  raise name unless hits.one?
  key=JSON.generate([path,owner,single,name])
  e=expected.find{|x|x["key"]==key}
  old=e.fetch("branches").fetch(0)
  raise unless old.end_with?(" -> true")
  fresh=old+"?"
  file="#{out}/sig/#{path}"
  src=File.read(file)
  anchor="  def #{name}: "
  raise unless src.lines.count(anchor+old+"\n")==1
  File.write(file,src.sub(anchor+old){anchor+fresh})
  e["branches"]=[fresh]
  decl=RBS::Parser.parse_signature(File.read(file)).last.select{|c|[owner,owner+"::_Record"].include?(c.name.to_s)}
  ms=decl.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==name && m.kind==:instance}
  raise unless ms.one?
  actual.find{|x|x["key"]==key}["branches"]=ms.first.overloads.map{|o|o.method_type.to_s}
  r.merge!("type"=>"true?","decoded"=>"true?","status"=>"corrected")
  rules[id]=["true?",stem,hits.first]
end
raise unless expected==actual
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
File.write("#{out}/certificate.json",JSON.generate([expected,actual]))
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,
  requires:["exact ActiveRecord update! and save! dispatch, normal true or absorbed rollback nil",
            "no inference about persistence from nil; withdraw if dispatch changes"]}))
