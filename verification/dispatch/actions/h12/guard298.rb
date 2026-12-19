require_relative "memo293"
def guarded(d,scope,path)
  return unless Prism::StatementsNode===d.body && d.body.body.one?
  branch=d.body.body.first
  return unless Prism::IfNode===branch && !branch.subsequent && branch.statements&.body&.one?
  guard=branch.predicate
  return unless Prism::CallNode===guard && !guard.receiver && !guard.arguments && !guard.block
  n=branch.statements.body.first
  return unless Prism::InstanceVariableOrWriteNode===n
  fact=Memo293.infer(d.copy(body:branch.statements),scope,path,{n.name=>[n]})
  return unless Hash===fact
  fact.merge(guard:guard.slice,offset:guard.location.start_offset,fallthrough:"nil",
    type:"() -> ::#{fact[:target]}?",deps:fact[:deps]+["guard_normal","writer_closure"])
end
rows=JSON.parse(File.read(ARGV.first))
proof=[]
rows.select{|r|r["result"]=="shape"}.each do |r|
  walk=lambda do |n,scope|
    case n
    when Prism::ClassNode,Prism::ModuleNode
      m=Memo293.resolve(n.constant_path.slice,scope)
      next unless Module===m
      scope=[m]+scope.reject{|a|a==Object}
    when Prism::SingletonClassNode then next
    when Prism::DefNode
      next unless n.location.start_line==r["line"]
      f=guarded(n,scope,r["path"])
      if f
        RBS::Parser.parse_method_type(f[:type])
        proof<<r.merge("result"=>f)
      end
      next
    end
    n.compact_child_nodes.each{|c|walk.call(c,scope)}
  end
  walk.call(Prism.parse_file(r["path"]).value,[Object])
end
raise unless proof.size==1
fact=proof.first.fetch("result")
obj=RBS::Prototype::Runtime.allocate
obj.instance_variable_set(:@env,RBS::Environment.new)
raise unless obj.todo_object.nil?
obj.instance_variable_set(:@todo,true)
saved=obj.todo_object
raise unless saved.class.name==fact[:target] && obj.todo_object.equal?(saved)
obj.instance_variable_set(:@todo,false)
raise unless obj.todo_object.nil?
obj.instance_variable_set(:@todo,true)
raise unless obj.todo_object.equal?(saved)
obj.instance_variable_set(:@todo_object,42)
raise unless obj.todo_object==42
File.write(ARGV.fetch(1),JSON.pretty_generate(proof))
p fact
