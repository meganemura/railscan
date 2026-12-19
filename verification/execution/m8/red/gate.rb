require "steep"
require "sigfactory/scarp_project"
require "sigfactory/workspace"
require "tmpdir"
include Sigfactory
src="def m(item)\n  h = {'v'=>3,'f'=>item}\n  send_it(h['f'])\n  1\nend"
root=Steep::Source.new_parser.parse(Parser::Source::Buffer.new("x.rb",1,source:src))
entry={"start"=>{"line"=>1},"method_name"=>"m","singleton"=>false,"class_name"=>"::Box","returns"=>[],"body_type"=>"::Integer","chosen_by_untyped"=>true}
pjt=ScarpProject.allocate
pjt.instance_variable_set(:@templates,{})
pjt.define_singleton_method(:tree){|_| [root,{}]}
pjt.define_singleton_method(:body_ends_in){|*| [{},{},Set.new]}
pjt.define_singleton_method(:built_ends_in){|*| Set.new}
pjt.define_singleton_method(:local_writes){|*| [Reassigned::LocalWrite.new(path:"x.rb",line:2,column:2,name:"h",type:"untyped",loose:true)]}
box=Class.new do
 def send_it(v) = @v=v
 attr_reader :v
end
box.class_eval(src)
obj=box.new
raise unless obj.m("x")==1 && obj.v=="x"
Dir.mktmpdir do |d|
 File.write("#{d}/x.rb",src)
 w=Workspace.allocate
 w.instance_variable_set(:@root,d)
 [[1,[entry],true],[0,[entry],false],[1,[entry,entry.merge("method_name"=>"n")],false],[1,[entry.merge("untyped_branch"=>true)],false]].each do |flag,rows,ok|
  ENV["SIGFACTORY_LITERAL_EXIT"]=flag.to_s
  pjt.define_singleton_method(:files_with_results){ {"x.rb"=>{"kind"=>"ruby","path"=>"x.rb","status"=>"typed","results"=>rows}} }
  keys=Set.new
  pjt.results(literal_exits:keys)
  defs,lines=w.send(:unfollowed_locals,pjt,{},["x.rb"],keys)
  p [keys,defs,lines]
  raise unless defs==(ok ? [] : ["x.rb:1"]) && lines==Set[["x.rb",3]]
 end
end
