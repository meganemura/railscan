require_relative "test/lib/sigfactory/overloads"
O=Sigfactory::Overloads
def observe(*xs,&b) = [xs.size,!!b]
n=0
(0..5).each do |pos|
  [false,true].product([{}, {x:1}, {"x"=>1}],[nil,proc{}],[false,true]).each do |label,h,b,splat|
    args=Array.new(pos,1)
    count,block= label ? observe(*args,k:1,**h,&b) : observe(*args,**h,&b)
    call=O::Call.new(splat ? 0 : pos,splat,label ? ["k"] : [],true,nil)
    target=O::Overload.new(count,0,false,[],[],false,block ? "required" : nil,"X",false)
    raise unless O.reachable?(target,call)
    n+=1
  end
end
puts "H5 #{n} reachable"
require "steep"
require_relative "test/lib/sigfactory/project"
["f(**{})","f(1,**x,&nil)","f(a:1,**x,&b)"].each do |source|
  args=Steep::Source.new_parser.parse(Parser::Source::Buffer.new("test.rb",1,source:source)).children.drop(2)
  c=Sigfactory::Project.allocate.send(:call_shape,args,false)
  raise unless c.keyword_splat && (source.include?("&") ? c.block.nil? : c.block==false)
  p c
end
