path="screen.rb"
s=File.read(path).sub(" counts=Hash.new(0)",<<~'CODE')
 docs=files.to_h{|path,_|[path,{"kind"=>"ruby","path"=>path,"status"=>"typed","results"=>[],"calls"=>[]}]}
 checker=ScarpProject.allocate
 checker.instance_variable_set(:@templates,{})
 checker.instance_variable_set(:@trees,{})
 checker.instance_variable_set(:@root,root)
 checker.define_singleton_method(:files_with_results){docs}
 counts=Hash.new(0)
CODE
s.sub!("   counts[:independent]",<<~'CODE'+"   counts[:independent]")
  docs[file]["results"]<<{"start"=>{"line"=>n.location.line},"method_name"=>n.children.first.to_s,"singleton"=>false,"returns"=>[],"body_type"=>"untyped"}
  docs[file]["calls"]<<{"method_name"=>"respond_to","start"=>{"line"=>key[0],"column"=>key[1]},"end"=>{"line"=>key[2],"column"=>key[3]},"return_type"=>"untyped","method_decls"=>[FormatArms::MIME_RESPONDS]}
CODE
s.sub!(" p [id,paths",<<~'CODE'+" p [id,paths")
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
CODE
File.write(path,s)
