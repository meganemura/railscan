require "prism"
require "json"
root=ARGV.fetch(0)
events=[]
Dir[root+"/app/**/*.rb"].sort.each do |path|
  t=Prism.parse_file(path)
  raise unless t.success?
  q=[[t.value,nil,[]]]
  until q.empty?
    n,scope,guards=q.pop
    scope=n.name if Prism::DefNode===n
    if Prism::CallNode===n && n.name==:set_authenticated_by
      arg=n.arguments.arguments.first
      raise unless !n.receiver && Prism::SymbolNode===arg
      if arg.unescaped=="oauth_token"
        raise unless scope==:resume_token && guards.include?("access_token = find_access_token_by_header")
      end
      events<<[scope,n.location.start_line,arg.unescaped]
    elsif n.respond_to?(:name) && %i[@access_token_by_header @authenticated_by].include?(n.name) && !n.is_a?(Prism::InstanceVariableReadNode)
      events<<[scope,n.location.start_line,n.type]
    end
    n.compact_child_nodes.each do |child|
      g=guards
      g=g+[n.predicate.slice] if Prism::IfNode===n && child.equal?(n.statements)
      q<<[child,scope,g]
    end
  end
end
puts JSON.generate(events)
raise unless events.size==6
