require "prism"
require "rbs"
require "json"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
files=JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
raise unless files["app/controllers/concerns/uploaded_files.rb"]=="6cc3e8e5fb45ef90b4093a7c40d156e84353a6d529d6fba55918d1c0c38ff838"
def call?(n,name)
  Prism::CallNode===n && n.name==name && !n.block && !n.safe_navigation?
end
def path_for(n)
  return unless call?(n,:permit) && n.arguments&.arguments&.all? { Prism::SymbolNode===_1 }
  r=n.receiver
  return unless call?(r,:require) || call?(r,:fetch)
  args=r.arguments&.arguments || []
  return unless Prism::SymbolNode===args.first
  return unless r.name==:require ? args.size==1 : args.size==2 && args.last.slice=="{}"
  return unless call?(r.receiver,:params) && !r.receiver.receiver && !r.receiver.arguments
  [r.name.to_s,"params from request","permit returns Parameters","no scalar or array permit override"]
end
plans=[]
calls=[]
files.each do |file,sha|
  next unless file.start_with?("app/") && file.end_with?(".rb")
  raise unless Digest::SHA256.file(root+"/"+file).hexdigest==sha
  tree=Prism.parse_file(root+"/"+file)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:uploaded_files_only
      calls << [file,n.location.start_line]
    end
    false
  end
  next unless file.start_with?("app/controllers/") && file.end_with?("_controller.rb")
  classes=tree.value.statements.body.grep(Prism::ClassNode)
  next unless classes.one?
  cl=classes.first
  cl.body.body.grep(Prism::DefNode).each do |fn|
    next if fn.receiver || fn.parameters || !(Prism::StatementsNode===fn.body) || !fn.body.body.one?
    expr=fn.body.body.first
    node=expr
    extra=[]
    if call?(expr,:uploaded_files_only) && !expr.receiver
      node=expr.arguments.arguments.first
      extra=["upload","private receiver dispatch","Parameters#reject preserves class"]
    elsif call?(expr,:with_defaults)
      node=expr.receiver
      extra=["with_defaults"]
    end
    deps=path_for(node)
    next unless deps
    plans << {owner:cl.constant_path.slice,name:fn.name.to_s,file:file.delete_prefix("app/controllers/").delete_suffix(".rb"),
      site:[file,expr.location.start_line,sha],deps:deps+extra}
  end
end
uploads=plans.select { _1[:deps].include?("upload") }
if !calls.empty? && calls.sort==uploads.map { _1[:site].take(2) }.sort
  plans << {owner:"UploadedFiles",name:"uploaded_files_only",file:"uploaded_files",site:calls,
    deps:uploads.flat_map { _1[:deps] }.uniq+["closed private entries"]}
end
FileUtils.cp_r(base,out)
changes=plans.reject { |p| p[:deps].include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(p[:owner]) }
changes.each do |plan|
  path=out+"/"+plan[:file]+".rbs"
  src=File.read(path)
  decl=RBS::Parser.parse_signature(src).last.find { _1.name.to_s=="::"+plan[:owner] }
  defs=decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==plan[:name] && _1.kind==:instance }
  raise unless defs.one? && defs.first.overloads.one? && defs.first.visibility==:private
  fn=defs.first.overloads.first.method_type.type
  loc=fn.return_type.location
  raise unless loc.source=="untyped"
  src[loc.start_pos...loc.end_pos]="::ActionController::Parameters"
  if plan[:owner]=="UploadedFiles"
    loc=fn.required_positionals.first.type.location
    raise unless loc.source=="untyped"
    src[loc.start_pos...loc.end_pos]="::ActionController::Parameters"
  end
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.generate({boot:,plans:,changes:,verified:false,rename:false,
 assumes:["ordinary controller lookup, standard request values only","missing and wrong receivers raise, no reflective entries"]}))
p changes.map { _1[:owner] }
