require "steep"
require "sigfactory/scarp_project"
require "sigfactory/workspace"
include Sigfactory
raise unless ENV.values_at("SIGFACTORY_TEST_SELF","SIGFACTORY_RESPOND_TO")==["1","1"]
contracts=Contracts.shipped
writers=(contracts.flat_map(&:typed).flat_map(&:writers)+contracts.flat_map(&:answered).flat_map(&:overridden_by)).uniq
raise if writers.empty?
%w[lb wb].each do |id|
 root=File.join("data",id)
 paths=Dir.chdir(root){Dir["{app,lib,test,spec}/**/*.rb"]}
 raise if paths.empty?
 files=paths.to_h{|f|[f,File.read(File.join(root,f))]}
 names=files.values.flat_map{|s| Assigned::Code.defined_names(Prism.parse(s).value)}.to_set
 names.merge(%i[raise fail]) if names.include?(Assigned::Code::UNKNOWN)
docs=files.to_h{|path,_|[path,{"kind"=>"ruby","path"=>path,"status"=>"typed","results"=>[],"calls"=>[]}]}
checker=ScarpProject.allocate
checker.instance_variable_set(:@templates,{})
checker.instance_variable_set(:@trees,{})
checker.instance_variable_set(:@root,root)
checker.define_singleton_method(:files_with_results){docs}
counts=Hash.new(0)

 files.each do |file,src|
  ast=Prism.parse(src)
  counts[:parse_error]+=1 unless ast.success?
  if file.start_with?("spec/","test/")
   counts[:tests]+=1
   off=Outline.calls(src,writers,bare_outside:true)
   on=Outline.calls(src,writers,bare_outside:false)
   counts[:removed]+=(off-on).size
   warn [id,file,off-on].inspect if off!=on
  end
  ast.value.breadth_first_search do |n|
   counts[:breaks]+=1 if n.type==:break_node && !n.arguments
   false
  end
  next unless src.include?("respond_to")
  tree=Steep::Source.new_parser.parse(Parser::Source::Buffer.new(file,1,source:src))
  next unless tree
  todo=[tree]
  todo.each do |n|
   todo.concat(n.children.grep(Parser::AST::Node))
   next unless n.type==:def && n.children.last
   body=n.children.last
   body=body.children.last while body&.type==:begin
   next unless body&.type==:block && body.children.first.children[1]==:respond_to
   counts[:terminal]+=1
   key=FormatArms.place(body.children.first)
   ty=FormatArms.type(body,->(k){k==key ? ["untyped",[FormatArms::MIME_RESPONDS]] : ["untyped",[]]},names)
docs[file]["results"]<<{"start"=>{"line"=>n.location.line},"method_name"=>n.children.first.to_s,"singleton"=>false,"returns"=>[],"body_type"=>"untyped"}
docs[file]["calls"]<<{"method_name"=>"respond_to","start"=>{"line"=>key[0],"column"=>key[1]},"end"=>{"line"=>key[2],"column"=>key[3]},"return_type"=>"untyped","method_decls"=>[FormatArms::MIME_RESPONDS]}
   counts[:independent]+=1 if ty
   seen=[]
   FormatArms.type(body,->(k){k==key ? ["untyped",[FormatArms::MIME_RESPONDS]] : (seen<<k;["::Object",[]])},names)
   counts[:requires_calls]+=1 unless seen.empty?
   warn [id,file,n.location.line,ty,seen.size].inspect
  end
 end
selected=docs.select{|_,d|!d["results"].empty?}.keys
off,on=["0","1"].map do |flag|
  ENV["SIGFACTORY_RESPOND_TO"]=flag
  checker.results(selected).map(&:body)
end
raise unless off.all?{|t| t=="untyped"} && on.size==counts[:terminal]
counts[:synthetic_changes]=on.zip(off).count{|x,y|x!=y}
raise unless counts[:synthetic_changes]==counts[:independent]
counts[:removed_calls]=files.sum do |path,src|
  next 0 unless path.start_with?("spec/","test/")
  names=Outline.calls(src,writers)-Outline.calls(src,writers,bare_outside:false)
  total=0
  Prism.parse(src).value.breadth_first_search do |n|
    total+=1 if Prism::CallNode===n && names.include?(n.name.to_s)
    false
  end
  total
end
 p [id,paths.size,writers.size,counts]
end
