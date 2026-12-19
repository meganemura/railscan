# Run inside dispatch-h7. Copies in a swap must see the original RHS.
require "sigfactory/changed_reads"
include Sigfactory
paths=[
  ["a, b = x, []","a"], ["a, b = [], x","b"],
  ["a=x; b=[]; a,b=b,a","b"], ["a=x; b=[]; a,b=b,a","a"],
  ["a, b = [], x","a"], ["a,b=x,[] if flag","a"]
]
paths.each do |setup,name|
  source="def test(x,flag)\n#{setup}\nreturn unless x.name\n#{name}.clear\nx.name.length\nend"
  record=Struct.new(:name){def clear = self.name=nil}.new("ok")
  instance=Class.new{class_eval(source)}.new
  actual=begin
    instance.test(record,true)
    false
  rescue NoMethodError
    raise if record.name
    true
  end
  calls=[3,5].map do |line|
    Parameters::Call.new(path:"p.rb",line:,name:"name",kind:"typed",receiver:nil,receiver_type:nil,
      reached:["::X#name"],arguments:[],keywords:{},spread:nil)
  end
  calls << calls.last.with(name:"length",receiver_type:"::String",reached:["::String#length"])
  flagged=ChangedReads.of({"p.rb"=>source},calls,Set["::X#name"],Set.new).any?
  p [setup,name,actual,flagged]
end
