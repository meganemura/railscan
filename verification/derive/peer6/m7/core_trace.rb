require "pathname"
require "sigtap"
require "sigtap/tap"
require "json"
env=RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
BUILDER=RBS::DefinitionBuilder.new(env:env)
def probe(c,m,args=[],&b)
  method=c.instance_method(m)
  seen=[]
  val=TracePoint.new(:call,:return) do |t|
    seen<< (t.event==:call ? method.parameters.map { |_,n| t.binding.local_variable_get(n) } : t.return_value)
  end.enable(target:method,&b)
  raise unless seen.size==2
  values,result=seen
  tap=Sigtap::Tap.allocate
  checker=Sigtap::Tap::Checker.new(self_class:c,builder:BUILDER,sample_size:10,unchecked_classes:[],instance_class:Object,class_class:Module)
  defn=BUILDER.build_instance(RBS::TypeName.parse("::#{c}")).methods.fetch(m)
  sig=Struct.new(:name,:defs,:method_types,:annotations).new(m,defn.defs,defn.method_types,defn.annotations)
  subject=Sigtap::Tap::Subject.new("#{c}##{m}",nil,method.parameters,sig,checker)
  recovered=tap.send(:readings,method.parameters,values)
  pass=lambda { |shapes| shapes.any? { |xs| [true,false].any? { |given| tap.send(:errors_of,subject,xs,result,false,given).empty? } } }
  [subject.label,args.map{|v|v.class.name},values.map{|v|v.class.name},result.class.name,val.class.name,pass.call(recovered),pass.call([args])]
end
if $PROGRAM_NAME == __FILE__
  rows=[]
  %i[first last sample].each do |m|
    rows<<probe(Array,m){["a"].send(m)}
    rows<<probe(Array,m,[1]){["a"].send(m,1)}
  end
  rows<<probe(Integer,:times){2.times{}}
  rows<<probe(Integer,:times){2.times}
  rows<<probe(Integer,:times){2.times{break 1}}
  rows<<probe(Kernel,:loop){loop{break 1}}
  rows<<probe(Kernel,:loop){loop}
  rows<<probe(Time,:initialize){Time.new}
  rows<<probe(Time,:initialize,[2024]){Time.new(2024)}
  path=Pathname.new("set")
  rows<<probe(Kernel,:require,[path]){require(path)}
  rows.each{|r|p r}
  File.write(ARGV.fetch(0),JSON.generate(rows))
  raise unless rows.each_index.reject{|i|rows[i][-2]}==[0,2,4,8,9,11,12,13]
  raise unless rows.each_index.reject{|i|rows[i][-1]}==[8,9,13]
  raise unless rows.values_at(8,9).all?{|r|r[3,2]==%w[NilClass Integer]}
end
