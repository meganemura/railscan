require "sigfactory"
klass=Class.new do
 def probe
   loop { raise StopIteration }
   self
 end
 def eigen(x)
   class << x; self; end
 end
end
x=klass.new
raise unless x.probe.equal?(x) && x.eigen(x).equal?(x.singleton_class)
pjt=Sigfactory::Project.allocate
{"loop { raise StopIteration }; self"=>true, "class << x; self; end"=>true, "1"=>false}.each do |text,want|
 node=Steep::Source.new_parser.parse(Parser::Source::Buffer.new("x.rb",1,source:text))
 raise text unless pjt.send(:hidden_exit?,node,->(n){ n.type==:block })==want
end
puts "MRI 2, selector 3"
