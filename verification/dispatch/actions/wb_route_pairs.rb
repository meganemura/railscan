require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
facts=JSON.parse(File.read(full+"/facts.json"))
pins={"router"=>"b937a3f2d9936ab06180bd55ce023e461bebb57bb91d9ea6d29bc861ea64d544",
 "parameters"=>"4b0cdf4021707ea1d4e92be08249311be754f5bf7cc053bb0b9ad586689bbce1",
 "finder_methods"=>"36632f337f1013198aead984030aafeba73c8b2d0806bde3083a211e897927c2",
 "key"=>"21cba3cc7e0f961e436cf900eee994ac6f6450ff784710f79f39122fb86839d0"}
pins.each { |k,v| raise k unless Digest::SHA256.file("tmp/locked1665/"+k+".rb").hexdigest==v }
routes=facts.fetch("routes")
classes={"Sections"=>53,"Pictures"=>54,"Pages"=>55,"Leafables"=>59,"Pages::Edits"=>71}
host=classes.to_h do |c,line|
  entries=routes.select { |r| r["controller"]=="::#{c}Controller" }
  raise unless entries.all? { |r| r["line"]==line }
  actions=entries.map { |r| r["action"] }.uniq.sort
  raise c unless actions==(line>=59 ? ["show"] : %w[create destroy edit index new show update])
  [c,entries.map { |r| r["action"] }]
end
rows=[
 ["set_book_leaf","set_leaf","Leaf","id",classes.keys.take(4),"D13c39a85051b","B69c79a26d9a8"],
 ["page_leaf_scoped","set_leaf","Leaf","page_id",["Pages::Edits"],"Dc96abf14cd80","Bac1d0ac7ce33"],
 ["pages/edits_controller","set_edit","Edit","id",["Pages::Edits"],"D7961a83eaac9","Bff2321a80582"]]
holds=ENV.fetch("HOLD","").split(",")
result=rows.map do |file,name,model,key,hosts,id,peer|
  raise unless facts["models"].one? { |m| m["name"]==model && m["primary_key"]=="id" }
  sig=File.read(base+"/"+file+".rbs")
  line=sig.lines.grep(/^  private def #{name}:/)
  raise unless line.one?
  normal="::"+model+(model=="Edit" ? "?" : "")
  raise unless line.first.end_with?(" -> "+normal+"\n")
  path="app/controllers/"+(file.include?("/") ? file : "concerns/"+file)+".rb"
  tree=Prism.parse_file(root+"/"+path)
  meth=tree.value.breadth_first_search { |n| Prism::DefNode===n && n.name.to_s==name }
  find=meth.body.breadth_first_search { |n| Prism::CallNode===n && n.name==:find }
  raise unless tree.success? && find.arguments.arguments.map(&:slice)==["params[:#{key}]"]
  entries=hosts.flat_map { |h| host[h].select { |a| %w[show edit update destroy].include?(a) }.map { |a| [h,a,classes[h]] } }
  depends=["recognition","merge","finder","pk/"+model,"lookup/"+file,"stable/"+file+"/"+key,*hosts.map { |h| "host/"+h }]
  depends+=["pk/Leaf","lookup/page_leaf_scoped","stable/page_leaf_scoped/page_id"] if model=="Edit"
  lost=depends & holds
  {id:id,peer:peer,key:key,entries:entries,site:[path,find.location.start_line],depends:depends,lost:lost,
   result:lost.empty? ? normal : nil,open_input:[normal,"::Array[::#{model}]"]}
end
File.write(out,JSON.pretty_generate(boot:boot,pins:pins,rows:result,
  requires:["only pinned member routes and callback order, standard nonwildcard captures",
   "path merge before lookup, no intervening parameter setter or alias writes",
   "unchanged relation dispatch and single primary key, last may return nil"],
  verified:false,rename:false))
