require "sigfactory/assigned"
cases={
 initial:'def set; @label=1; end',
 safe:'def initialize; @label=1; end',
 default:'def initialize(x=label); @label=1; end',
 early:'def initialize; return if true; @label=1; end',
 via_alias:'alias title label; def initialize; title; @label=1; end',
 inherited:'def initialize; @label=1; end; end;class D < C;def initialize;end',
 block:'def initialize; yield if block_given?; @label=1;end',
 passed:'def initialize; self; @label=1;end',
 boundary:'def initialize; @label=1; end; def self.blank; allocate;end'
}
cases.each do |id,body|
 s="class C; attr_reader :label; #{body};end"
 scope=Module.new
 scope.module_eval(s)
 k=scope.const_get(id==:inherited ? :D : :C)
 val=(id==:boundary ? k.blank : k.new).label
 p [id,Sigfactory::Assigned.variables({"c.rb"=>s},[]).first.settled?,val]
end
