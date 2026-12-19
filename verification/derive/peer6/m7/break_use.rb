require "open3"
require "json"
require "rbs"
out=ARGV.fetch(0)
ops=%w[bindLocal field tuple overwrite]
paths=(0..3).flat_map { |n| ops.repeated_permutation(n).to_a }
cases={"1"=>"number",'"s"'=>"text",""=>"absent","false"=>"falseValue"}
inputs=[]
defs=[]
cases.each do |src,result|
  paths.each do |steps|
    code="[1].each { break #{src} }"
    steps.each do |op|
      code=case op
           when "bindLocal" then "(x = #{code}; x)"
           when "field" then "(@saved = #{code}; @saved)"
           when "tuple" then "[#{code}]"
           when "overwrite" then "(#{code}; 1)"
           end
    end
    consumer=steps.reverse.reduce("done") do |n,op|
      fields={next:n}
      fields[:a]="number" if op=="overwrite"
      {op=>fields}
    end
    defs << "def use#{inputs.size} = #{code}"
    inputs << {result:result,consumer:consumer}
  end
end
File.write("#{out}/uses.rb",defs.join("\n"))
path="#{out}/uses.json"
File.write(path,JSON.generate(inputs))
log,status=Open3.capture2e("lean","--run","#{__dir__}/BreakUse.lean",path)
raise log unless status.success?
types=JSON.parse(log.lines.last)
raise unless types.size==defs.size
host=Class.new
host.class_eval(defs.join("\n"))
rbs="class Uses\n"+types.each_with_index.map { |t,i| "  def use#{i}: () -> #{t}\n" }.join+"end\n"
path="#{out}/uses.rbs"
File.write(path,rbs)
members=RBS::Parser.parse_signature(File.read(path)).last.fetch(0).members
raise unless members.size==types.size
def decode(x)
  case x
  when Integer,String then "::#{x.class}"
  when nil then "nil"
  when false then "false"
  when Array
    raise unless x.size==1
    "[#{decode(x.first)}]"
  else raise
  end
end
members.each_with_index do |m,i|
  raise unless m.kind==:instance && m.name.to_s=="use#{i}" && m.overloads.one?
  t=decode(host.new.public_send(m.name))
  raise unless types[i]==t && m.overloads.first.method_type.to_s.delete(" ")=="()->#{t}"
end
p types.tally
