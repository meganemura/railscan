require "json"
require "digest"
require "prism"
root,full,prefix,out=ARGV
proof=JSON.parse(File.read(prefix))
raise unless proof.fetch("boot")==Digest::SHA256.file(full+"/facts.json").hexdigest
f=JSON.parse(File.read(full+"/facts.json"))
defs=f["controllers"].to_h{|c|[c["name"],c["defined"]]}
# Only walk into the first evaluated subexpression, never through another call.
def first_value(n)
  case n
  when Prism::StatementsNode then first_value(n.body.first)
  when Prism::LocalVariableWriteNode,Prism::InstanceVariableWriteNode then first_value(n.value)
  when Prism::IfNode,Prism::UnlessNode then first_value(n.predicate)
  when Prism::AndNode,Prism::OrNode then first_value(n.left)
  when Prism::CallNode
    return first_value(n.receiver) if n.receiver
    first_value(n.arguments&.arguments&.first)
  when Prism::ArgumentsNode then first_value(n.arguments.first)
  when Prism::ReturnNode then first_value(n.arguments)
  when Prism::ParenthesesNode then first_value(n.body)
  when Prism::InstanceVariableReadNode then n
  end
end
rows=proof.fetch("edges").filter_map do |r|
  next unless r["at_body"]
  loc=defs.fetch(r["owner"])[r["action"]]
  row=r.slice("owner","action","route_count","at_body","gap_deps","lookup")
  next row.merge(reason:"no_definition") unless loc
  file=loc.fetch("path")
  src=File.binread(root+"/"+file)
  raise unless Digest::SHA256.hexdigest(src)==f["inputs"]["files"].fetch(file)
  tree=Prism.parse(src)
  raise unless tree.success?
  hits=[]
  tree.value.breadth_first_search do |n|
    hits<<n if Prism::DefNode===n && !n.receiver && n.name.to_s==r["action"] && n.location.start_line==loc["line"]
    false
  end
  next row.merge(reason:"ambiguous") unless hits.one?
  decl=hits.first
  reads=[]
  decl.breadth_first_search do |n|
    reads<<n.location.start_offset if Prism::InstanceVariableReadNode===n && n.name.to_s==r["at_body"].first
    false
  end
  first=first_value(decl.body) unless decl.parameters
  safe=first && reads.include?(first.location.start_offset) ? first.location.start_offset : nil
  row.merge(file:,reads:,first:safe,unresolved:reads-[safe])
end
p [rows.size,rows.count{|r|r["route_count"]>0},rows.sum{|r|r[:reads].to_a.size},rows.count{|r|r[:first]}]
File.write(out,JSON.generate({rows:,prefix:Digest::SHA256.file(prefix).hexdigest,verified:false,rename:false,
  assumptions:"ordinary action dispatch with no preceding effect through dispatch, parameters or hooks; other syntactic reads remain unproved"}))
