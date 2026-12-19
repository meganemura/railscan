require "rbs"
require "json"
require "open3"
out=ARGV.fetch(0)
core=File.join(Gem.loaded_specs.fetch("rbs").full_gem_path,"core/array.rbs")
array=RBS::Parser.parse_signature(File.read(core)).last.find { |d| d.name.to_s=="Array" }
each_method=array.members.grep(RBS::AST::Members::MethodDefinition).find { |m| m.name==:each }
raise unless each_method.overloads.map { |o| o.method_type.to_s }.include?("() -> Enumerator[E, self]")
fixtures={"numbers"=>[1,2],"strings"=>["x"],"flags"=>[true,false]}
types={Integer=>"::Integer",String=>"::String",TrueClass=>"bool",FalseClass=>"bool"}
facts=fixtures.transform_values do |values|
  names=values.map { |v| types.fetch(v.class) }.uniq
  raise unless names.one?
  names.first
end
src="class Drain\n"+fixtures.map do |name,values|
  "  def self.#{name}\n    e = #{values.inspect}.each\n    Kernel.loop { e.next }\n  end\n"
end.join+"end\n"
File.write("#{out}/source.rb",src)
load File.expand_path("#{out}/source.rb")
fixtures.each { |name,xs| raise unless Drain.public_send(name)==xs }
sig="class ::Drain\n"+facts.map { |name,e| "  def self.#{name}: () -> ::Array[#{e}]\n" }.join+"end\n"
File.write("#{out}/candidate.rbs",sig)
def decode(src,facts)
  ds=RBS::Parser.parse_signature(src).last
  raise unless ds.one? && ds.first.name.to_s=="::Drain"
  members=ds.first.members
  raise unless members.map { |m| m.name.to_s }==facts.keys
  members.map do |m|
    raise unless m.kind==:singleton && !m.overloading? && m.overloads.one?
    mt=m.overloads.first.method_type
    output=mt.type.return_type.to_s
    raise unless mt.to_s=="() -> #{output}"
    name=m.name.to_s
    literals,tokens=facts.fetch(name)
    element=literals.first
    input=RBS::Parser.parse_type("::Enumerator[#{element}, ::Array[#{element}]]")
    {name:name,tokens:tokens,literals:literals,element:input.args.first.to_s,terminal:input.args.last.to_s,output:output}
  end
end
require_relative "loop_source"
source=File.read("#{out}/source.rb")
recovered=recover(source)
raise unless recovered.transform_values { |pair| pair.first.first }==facts
["break 1","e.rewind","e.next; e.next","other.next"].each { |bad| raise if recover(source.sub("e.next",bad)) }
raise if recover(source.sub("[1, 2]",%q{[1, "x"]}))
rows=decode(File.read("#{out}/candidate.rbs"),recovered)
%w[bot untyped nil ::Integer].each do |bad|
  rows.concat(decode(sig.gsub(/::Array\[[^\]]+\]/,bad),recovered))
end
rows.first(3).each do |r|
  rows<<r.merge(literals:[])
  rows<<r.merge(literals:r[:literals]+["nil"])
  rows<<r.merge(terminal:"::Array[::Symbol]",output:"::Array[::Symbol]")
end
def test(out,rows,rbs="candidate.rbs")
  file="#{out}/rows.json"
  File.write(file,JSON.generate(rows))
  log,status=Open3.capture2e("lean","--run","#{__dir__}/LoopRead.lean",file,"#{out}/source.rb","#{out}/#{rbs}")
  raise log unless status.success?
  JSON.parse(log.lines.last)
end
raise unless test(out,rows)==[false,[true]*3+[false]*21]
good=rows.first(3)
forged=good.dup
forged[0]=good.last.merge(name:"numbers")
raise unless test(out,forged)==[false,[true]*3]
raise unless test(out,good.reverse)==[false,[true]*3]
File.write("#{out}/edited.rbs",sig.sub("::Integer","::String"))
raise unless test(out,good,"edited.rbs")==[false,[true]*3]
raise unless test(out,good)==[true,[true]*3]
puts sig
