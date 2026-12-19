# Independent structural replay for the M7 scalar/nullable subset.
# Trusted here: Prism, source bytes and inventory of files. This never runs Ruby app code.
require "prism"
require "rbs"
require "json"
require "digest"

class Replay
  attr_reader :keys, :count
  def initialize(sha)
    @sha=sha
    @keys=[]
    @count=0
  end

  def site(n,arg,name)
    l=n.location
    stem="#{@sha}:#{l.start_offset}:#{l.end_offset}:#{name}:"
    raise arg unless arg.start_with?(stem) && arg.delete_prefix(stem).match?(/\A(?:0|[1-9]\d*)\z/)
    raise arg if keys.include?(arg)
    keys << arg
    arg
  end

  def match(n,e)
    return match(n.statements,e) if Prism::ElseNode===n
    return match(n.body,e) if Prism::ParenthesesNode===n
    @count+=1
    op,arg,xs=e.fetch("node").fetch_values("op","arg","xs")
    want,value,children=case n
    when nil,Prism::NilNode then ["nil","",[]]
    when :implicit,Prism::SelfNode then ["self","",[]]
    when Prism::StatementsNode then ["seq","",n.body]
    when Prism::IfNode then ["if","",[n.predicate,n.statements,n.subsequent]]
    when Prism::AndNode then ["and","",[n.left,n.right]]
    when Prism::OrNode then ["or","",[n.left,n.right]]
    when Prism::InstanceVariableReadNode then ["field",n.name.to_s,[]]
    when Prism::InstanceVariableWriteNode then ["put",n.name.to_s,[n.value]]
    when Prism::LocalVariableReadNode then ["get",n.name.to_s,[]]
    when Prism::LocalVariableWriteNode then ["let",n.name.to_s,[n.value]]
    when Prism::StringNode then ["str",n.unescaped,[]]
    when Prism::SymbolNode then ["sym",n.unescaped,[]]
    when Prism::ConstantReadNode then ["constant",site(n,arg,n.slice),[]]
    when Prism::ConstantPathNode then ["constant",site(n,arg,n.slice),[n.parent].compact]
    when Prism::ArrayNode then ["array","",n.elements]
    when Prism::KeywordHashNode,Prism::HashNode
      pairs=n.elements.flat_map{|pair|raise unless Prism::AssocNode===pair;[pair.key,pair.value]}
      [Prism::KeywordHashNode===n ? "kwargs" : "hash","",pairs]
    when Prism::CallNode
      raise if n.block || n.attribute_write?
      [n.safe_navigation? ? "safe_call" : "call",site(n,arg,n.name),[n.receiver||:implicit,*n.arguments&.arguments]]
    else raise n.type.to_s
    end
    raise [op,arg,want,value].inspect unless [op,arg]==[want,value] && children.length==xs.length
    children.zip(xs).each{|child,x|match(child,x)}
  end
end

def definitions(node,owner="",out=[])
  if Prism::ModuleNode===node || Prism::ClassNode===node
    path=node.constant_path.slice
    owner=path.start_with?("::") ? path : "#{owner}::#{path}"
  elsif Prism::SingletonClassNode===node || Prism::BlockNode===node
    return out
  elsif Prism::DefNode===node
    out << [owner,node] unless node.receiver
    return out
  end
  node.compact_child_nodes.each{|child|definitions(child,owner,out)}
  out
end

def result_keys(expr)
  op,key,xs=expr.fetch("node").fetch_values("op","arg","xs")
  case op
  when "call" then [key]
  when "seq","put" then result_keys(xs.fetch(0))
  when "and","or" then xs.flat_map{|x|result_keys(x)}
  when "if" then xs.drop(1).flat_map{|x|result_keys(x)}
  when "nil" then []
  else raise op
  end
end

def audit(root,rows,slots,file)
  parsed=RBS::Parser.parse_signature(file).last
  raise unless parsed.size==rows.size && rows.map{|r|r["line"]}.uniq.size==rows.size
  nodes=sites=0
  parsed.zip(rows).each do |d,row|
    owner,side,name,slot,ty=slots.fetch(row.fetch("line")-1).split("\t")
    raise unless [owner,side,slot,ty]==[d.name.to_s,"false","return",row.fetch("ty")]
    raise unless d.members.one?
    m=d.members.first
    raise unless m.name.to_s==name && m.kind==:instance && m.overloads.one? && !m.overloading?
    raise unless m.overloads.first.method_type==RBS::Parser.parse_method_type("() -> (#{ty})")
    source=row.fetch("source")
    data=File.binread(File.join(root,source.fetch("file")))
    raise unless Digest::SHA256.hexdigest(data)==source.fetch("sha")
    ast=Prism.parse(data)
    raise unless ast.success?
    defs=definitions(ast.value).select{|o,n|o==owner && n.name.to_s==name}
    raise unless defs.one?
    n=defs.first.last
    raise unless !n.parameters && [n.location.start_offset,n.location.end_offset]==source.fetch_values("start","stop")
    check=Replay.new(source["sha"])
    check.match(n.body,row.fetch("expr"))
    raise "dependency mismatch" unless result_keys(row.fetch("expr"))==row.fetch("sites")
    raise unless (row.fetch("sites")-check.keys).empty?
    nodes+=check.count
    sites+=check.keys.size
  end
  [rows.size,nodes,sites]
end

return unless $PROGRAM_NAME == __FILE__
root,out=ARGV
rows=JSON.parse(File.read("#{out}/ledger.json"))
slots=File.readlines("#{out}/slots.tsv",chomp:true)
file=File.read("#{out}/delta.rbs")
p audit(root,rows,slots,file)

def must_reject
  yield
rescue RuntimeError
  return
else
  raise "mutation accepted"
end

# This second overload parses and keeps the first result unchanged.
wide=file.sub("() -> bool","() -> bool\n    | (::String) -> nil")
raise unless RBS::Parser.parse_signature(wide).last.first.members.first.overloads.size==2
must_reject {audit(root,rows,slots,wide)}
must_reject {audit(root,rows,slots,file+file)}
must_reject {audit(root,rows,slots,file.sub("() -> bool","() -> bool\n    | ..."))}
rows.each_with_index do |row,i|
  dropped=rows.dup
  dropped[i]=row.merge("sites"=>row["sites"].drop(1))
  must_reject {audit(root,dropped,slots,file)}
  key=row.fetch("sites").first
  forged=JSON.parse(JSON.generate(rows).gsub(key,key.sub(/:[^:]+:(\d+)\z/,':invented:\1')))
  must_reject {audit(root,forged,slots,file)}
end
