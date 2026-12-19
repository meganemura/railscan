require "steep"
require "sigfactory/scarp_project"
include Sigfactory
def parse(s) = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("x.rb",1,source:s))
pjt=Project.allocate
def f(*xs,&b) = [xs.length,!!b]
["*", "**", "&", "..."].each do |kind|
  source="def forward(#{kind}) = f(#{kind})"
  args=parse(source).children.last.children.drop(2)
  shape=pjt.send(:call_shape,args,false)
  eval(source)
  actual=[forward]
  actual<<forward(1) if ["*","..."].include?(kind)
  actual<<forward(x:1) if ["**","..."].include?(kind)
  actual<<forward{} if ["&","..."].include?(kind)
  actual.each do |n,b|
    o=Overloads::Overload.new(n,0,false,[],[],false,b ? "required" : nil,"X",false)
    raise [shape,n,b].inspect unless Overloads.reachable?(o,shape)
  end
  p [kind,shape,actual]
end
record=Results::Result.new("x.rb",1,"::Box","m",false,"untyped",nil,nil,[],false)
def check(row,body,t,unknown=Set.new)
  file={"results"=>[{"body_type"=>t,"chosen_by_untyped"=>true}]}
  root=parse("def m; #{body}; end")
  ScarpProject.allocate.send(:with_literal_exits,file,[row],root,{},unknown).first.body
end
def effect = 7
['"ok"','"#{effect}"','1','1.2',':x'].each do |last|
  body="effect; #{last}"
  eval("def m; #{body}; end")
  type="::#{m.class}"
  raise unless check(record,body,type)==type
  raise unless check(record,body,type,Set[[1,"m",false]])=="untyped"
  raise unless check(record.with(built:true),body,type)=="untyped"
end
['effect; render("a")','effect; redirect_to("/login")','return 7; "ok"','effect; "#{return 7}"','effect; begin; "ok"; ensure; return 3; end','effect; "x".to_i'].each do |body|
  raise body unless check(record,body,"::String")=="untyped"
end
puts "literal 5 MRI, 16 negative"
require "tmpdir"
Dir.mktmpdir do |root|
  File.write("#{root}/Steepfile","target :probe do\n  signature \".\"\n  check \".\"\nend\n")
  File.write("#{root}/probe.rb",<<~SRC)
    class Probe
      def empty = f(1, **{})
      def mixed(h) = f(1, **h)
      def star(xs) = f(1,*xs)
      def cb(b) = g(1,&b)
    end
  SRC
  File.write("#{root}/probe.rbs",<<~RBS)
    class Probe
      def f: (Integer, Hash[Symbol, Integer]) -> String
           | (Integer) -> Integer
      def g: (Integer) { () -> void } -> String
           | (Integer) -> Integer
      def empty: () -> untyped
      def mixed: (Hash[Symbol, Integer]) -> untyped
      def star: (Array[Hash[Symbol, Integer]]) -> untyped
      def cb: ((^() -> void) | nil) -> untyped
    end
  RBS
  project=Project.new(root)
  p project.results.to_h { [_1.name,_1.body] }
  p project.failed
end
