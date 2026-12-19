require "sigfactory/assigned"
require "sigfactory/results"
include Sigfactory
['def fail = nil','define_method(:fail) { nil }','define_method("fail") { nil }','attr_reader :fail'].each do |decl|
 s="class C; #{decl}; def initialize(ok); if ok; @x=1; else; fail; end; end; def read; @x; end; end"
 mod=Module.new
 mod.module_eval(s)
 v=Assigned.variables({"t.rb"=>s},[],plain:true).first
 write=Results::Assignment.new(path:"t.rb",line:1,owner:"::C",name:"@x",type:"::Integer",within:"initialize",singleton:false)
 p [decl,v.settled?,Results.variable([write],false,v.settled?).first,mod.const_get(:C).new(false).read]
end
