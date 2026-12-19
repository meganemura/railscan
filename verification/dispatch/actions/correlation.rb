require "prism"
require "json"
require "digest"

# Certificate for the shape: bad = if !(v = lookup) then "..." ...
# followed immediately by an unconditional return on bad.
def witness(method,line,column)
  return unless Prism::StatementsNode === method.body
  assignment,gate,*tail = method.body.body
  return unless Prism::LocalVariableWriteNode === assignment && Prism::IfNode === assignment.value
  test = assignment.value.predicate
  return unless Prism::CallNode === test && test.name == :! && Prism::ParenthesesNode === test.receiver
  inner = test.receiver.body
  return unless inner.body.one? && Prism::LocalVariableWriteNode === inner.body.first
  init = inner.body.first
  return unless init.name != assignment.name && Prism::CallNode === init.value
  yes = assignment.value.statements
  return unless yes.body.one? && Prism::StringNode === yes.body.first
  return unless Prism::IfNode === gate && !gate.subsequent && Prism::LocalVariableReadNode === gate.predicate &&
    gate.predicate.name == assignment.name && Prism::ReturnNode === gate.statements.body.last
  return if method.breadth_first_search do |n|
    n != init && n.respond_to?(:name) && n.name == init.name &&
      (n.type.to_s.include?("write") || n.type.to_s.include?("target") || n.type.to_s.include?("parameter"))
  end
  return unless tail.any? { _1.location.start_line <= line && line <= _1.location.end_line }
  call = method.breadth_first_search do |n|
    Prism::CallNode === n && n.location.start_line == line && Prism::LocalVariableReadNode === n.receiver &&
      n.receiver.name == init.name && [n.location.start_column,n.message_loc&.start_column].include?(column)
  end
  return unless call
  {local:init.name,error:assignment.name,lookup:init.value.name,method:method.name,
   path:[init,yes.body.first,gate.predicate,gate.statements.body.last,call].map { _1.location.start_offset }}
end

root,dir = ARGV
changes = JSON.parse(File.read("#{dir}/changes.json"))
results = changes["added"].filter_map do |path,location,code,header|
  next unless code == "Ruby::NoMethod" && header.include?(" | nil)")
  src = File.binread("#{root}/#{path}")
  line,col = location.values_at("line","column")
  node = Prism.parse(src).value.breadth_first_search { |x| Prism::DefNode === x && x.location.start_line <= line && line <= x.location.end_line }
  next unless node && (proof = witness(node,line,col))
  proof.merge(file:path,sha:Digest::SHA256.hexdigest(src),line:,accepted:false)
end
p results.map { _1.values_at(:method,:line) }
File.write("#{dir}/correlation.json",JSON.pretty_generate(results))
