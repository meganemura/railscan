require_relative "../../bridge133"
require "rbs"
root,path,out=ARGV
raise unless Bridge133.sha(path)=="05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863"
ledger=JSON.parse(File.read(path))
rows=Bridge133.inventory(root)
raise unless rows.flat_map{|r|r[:slots].map{|s|s[:id]}}==ledger.map(&:first)
def invisible(body)
  nodes=[body]
  nodes.each{|x|nodes.concat(x.compact_child_nodes)}
  nodes.none? do |x|
    (x.respond_to?(:name) && x.name==:args) ||
      %i[super_node forwarding_super_node forwarding_arguments_node yield_node].include?(x.type) ||
      (Prism::CallNode===x && %i[binding eval local_variables send __send__ public_send].include?(x.name))
  end
end
["args.length","super","eval('args')","binding"].each{|s|raise if invisible(Prism.parse("def test(*args); #{s}; end").value.statements.body.first.body)}
entries=rows.filter_map do |r|
  i=r[:slots].first[:index]
  next if ledger[i].last || r[:signature]!=[["rest","args"]] || !invisible(r[:node].body)
  owner,side,name=r[:key]
  raise unless side=="instance" && name=="perform"
  [i,owner,ledger[i+1].last,r[:sha]]
end
raise entries.inspect unless entries.map(&:first)==[399,426,443]
Dir.mkdir(out)
File.write("#{out}/dependencies.json",JSON.generate(entries))
file="#{out}/rest.rbs"
File.write(file,entries.map{|_,owner,t,_|"class #{owner}\n  def perform: [A] (*A) -> (#{t})\nend\n"}.join)
decls=RBS::Parser.parse_signature(File.read(file)).last
raise unless decls.size==entries.size
decls.zip(entries).each do |d,(_,owner,t,_)|
  m=d.members.fetch(0)
  mt=m.overloads.fetch(0).method_type
  a=mt.type.rest_positionals.type
  raise unless d.name.to_s==owner && m.name==:perform && m.kind==:instance &&
    mt.type_params.map(&:name)==[:A] && RBS::Types::Variable===a && a.name==:A &&
    mt.type.return_type.to_s==t
end
abort unless system("lean","#{__dir__}/RestFrame.lean")
puts File.read(file)
