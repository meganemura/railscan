require "steep"
require "sigfactory/scarp_project"
include Sigfactory
def parse(s) = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("x.rb",1,source:s))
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
