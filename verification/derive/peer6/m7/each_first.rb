require "prism"
require "open3"
require "json"
require "rbs"
require "fileutils"
out=ARGV.fetch(0)
FileUtils.mkdir_p(out)
def lower(n)
  return unless Prism::CallNode===n && n.name==:each && !n.arguments &&
    n.call_operator=="." && Prism::ArrayNode===n.receiver && Prism::BlockNode===n.block
  b=n.block
  return unless Prism::StatementsNode===b.body && b.body.body.one?
  br=b.body.body.first
  return unless Prism::BreakNode===br && br.keyword=="break"
  if b.parameters
    return unless b.parameters.slice=="|arg|" && br.arguments&.arguments&.one?
    x=br.arguments.arguments.first
    return unless Prism::LocalVariableReadNode===x && x.name==:arg && x.depth==0
  else
    return if br.arguments
  end
  return unless n.receiver.opening=="["
  literals={[:integer_node,"1"]=>"number",[:string_node,'"s"']=>"text",[:nil_node,"nil"]=>"absent",[:false_node,"false"]=>"falseValue"}
  items=n.receiver.elements.map { |e| literals.fetch([e.type,e.slice]) { return } }
  {echoArg:!!b.parameters,items:items}
end
atoms=["1",'"s"',"nil","false"]
arrays=(0..3).flat_map { |n| atoms.repeated_permutation(n).to_a }
src=arrays.product(["break","|arg| break arg"]).each_with_index.map do |(xs,b),i|
  "def sample#{i} = [#{xs.join(",")}].each { #{b} }"
end.join("\n")
File.write("#{out}/methods.rb",src)
tree=Prism.parse(src)
raise unless tree.success?
inputs=tree.value.statements.body.map { |n| lower(n.body.body.fetch(0)) or raise n.slice }
controls=['%w[1].each { |arg| break arg }','%i[nil].each { |arg| break arg }','[1].each { next }','[1].each { break if false }','[1].each { |arg| break 2 }',
  '[1].each { |arg| arg = nil; break arg }','[1].reverse_each { break }',
  '[*xs].each { break }','[1].each { |arg| break arg, arg }','[1].each { break "s" }']
controls.each do |c|
  p=Prism.parse(c)
  raise c unless p.success? && !lower(p.value.statements.body.first)
end
path="#{out}/rows.json"
File.write(path,JSON.generate(inputs))
log,status=Open3.capture2e("lean","--run","#{__dir__}/EachFirst.lean",path)
raise log unless status.success?
answers=JSON.parse(log.lines.last)
raise unless answers.size==inputs.size
sig=answers.each_with_index.map { |a,i| "  def sample#{i}: () -> #{a}" }.join("\n")
file="#{out}/sample.rbs"
File.write(file,"class Sample\n#{sig}\nend\n")
decls=RBS::Parser.parse_signature(File.read(file)).last
raise unless decls.one? && decls.first.name.to_s=="Sample" && decls.first.members.size==answers.size
host=Class.new
host.class_eval(src)
obj=host.new
decls.first.members.each_with_index do |m,i|
  raise unless m.kind==:instance && m.name.to_s=="sample#{i}" && m.overloads.one?
  result=obj.public_send(m.name)
  type=case result
       when Integer,String then "::#{result.class}"
       when nil then "nil"
       when false then "false"
       when [] then "::Array[bot]"
       else raise
       end
  raise unless m.overloads.first.method_type.to_s=="() -> #{type}" && answers[i]==type
end
p answers.tally
