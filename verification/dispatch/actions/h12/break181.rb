require "prism"
require "json"
require "digest"
root,report=ARGV
rows=[]
JSON.parse(File.read("#{root}/#{report}.json"))["files"].each do |f|
  next unless f["kind"]=="ruby"
  src=File.read("#{root}/#{f["path"]}")
  tree=Prism.parse(src)
  raise if tree.failure?
  walk=lambda do |n,target|
    if Prism::BreakNode===n
      calls=f["calls"].select do |c|
        target && c["start"]=={"line"=>target.location.start_line,"column"=>target.location.start_column} && c["method_name"]==target.name.to_s
      end
      rows<<{path:f["path"],digest:Digest::SHA256.hexdigest(src),line:n.location.start_line,
             value:n.arguments ? "unknown" : "nil",matches:calls,verified:false}
    end
    target=nil if [Prism::LambdaNode,Prism::DefNode,Prism::WhileNode,Prism::UntilNode,Prism::ForNode].any?{|k|k===n}
    n.compact_child_nodes.each{|c|walk.call(c,Prism::CallNode===n && Prism::BlockNode===c && c.equal?(n.block) ? n : target)}
  end
  walk.call(tree.value,nil)
end
File.write("#{root}/break181.json",JSON.pretty_generate(rows))
p rows.map{|r|[r[:line],r[:value],r[:matches].map{|c|c.values_at("method_decls","return_type")}]}
def via(&block)
  [1].each(&block)
  :normal
end
raise unless (via {break 42})==42 && (via {next 42})==:normal
raise unless ([1].reverse_each {break}).nil? && ([1].each {break}).nil?
raise unless ([1].each { [2].each { break } })==[1]
