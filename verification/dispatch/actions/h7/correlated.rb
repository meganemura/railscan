require "sigfactory/changed_reads"
include Sigfactory

# For Boolean inputs with standard negation, the flag is tested for
# truthiness. Enumerate both Boolean inputs before trying custom negation.
["if","unless"].product(["if","unless"],[false,true]).each do |copy,write,flip|
  setup="a=[]; a=x #{copy} flag"
  setup+="; flag=!flag" if flip
  source="def test(x,flag)\n#{setup}\nreturn unless x.name\na.clear #{write} flag\nx.name.length\nend"
  instance=Class.new{class_eval(source)}.new
  bad=[true,false].select do |flag|
    record=Struct.new(:name){def clear = self.name=nil}.new("ok")
    begin
      instance.test(record,flag)
      false
    rescue NoMethodError => e
      raise unless e.name==:length && record.name.nil?
      true
    end
  end
  expected=(copy==write) ^ flip
  raise unless !bad.empty? == expected
  calls=[3,5].map do |line|
    Parameters::Call.new(path:"p.rb",line:,name:"name",kind:"typed",receiver:nil,receiver_type:nil,
      reached:["::X#name"],arguments:[],keywords:{},spread:nil)
  end
  calls << calls.last.with(name:"length",receiver_type:"::String",reached:["::String#length"])
  flagged=ChangedReads.of({"p.rb"=>source},calls,Set["::X#name"],Set.new).any?
  p [copy,write,flip,expected,flagged]
end

# The Boolean-only oracle is not an argument for pruning a call to !.
# An ordinary Ruby object can return itself and preserve truthiness.
class Sticky
  def ! = self
end
flag=Sticky.new
x=Struct.new(:name){def clear = self.name=nil}.new("ok")
a=[]
a=x if flag
flag=!flag
a.clear if flag
raise unless x.name.nil?
