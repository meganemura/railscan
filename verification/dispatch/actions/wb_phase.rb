require "prism"
module DeadlinePhase
  def self.compute(edges,roots)
    states=roots.map { |r| [r,:before] }.uniq
    states.each do |name,state|
      edges.each do |from,to,_,writes|
        next unless from==name
        pair=[to,writes ? :after : state]
        states << pair unless states.include?(pair)
      end
    end
    states
  end

  # The caller pins the entire source. The only transfer is completion of
  # the first statement of fetch. Calls in its RHS retain the input state.
  def self.check(src,revoke)
    tree=Prism.parse(src)
    raise unless tree.success?
    nodes=[tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    defs=nodes.grep(Prism::DefNode).reject(&:receiver)
    names=defs.map(&:name)
    raise unless names.uniq==names
    write=defs.find { _1.name==:fetch }.body.body.first
    raise unless Prism::InstanceVariableWriteNode===write && write.name==:@deadline
    edges=[]
    defs.each do |fn|
      body=[fn.body]
      body.each { body.concat(_1.compact_child_nodes) }
      body.grep(Prism::CallNode).each do |c|
        next unless names.include?(c.name) && (!c.receiver || Prism::SelfNode===c.receiver)
        edges << [fn.name,c.name,c.location.start_line,fn.name==:fetch && c.location.start_offset>=write.location.end_offset,c.location.start_column]
      end
    end
    obligations=["closed private entries","lexical self through timeout and response blocks",
                 "no reentrant pre-write reads","stable dispatch and deadline writes"]
    roots=[:initialize,:fetch]
    roots+=names if obligations.include?(revoke) || revoke=="fetch dominates private reads"
    states=compute(edges,roots)
    sites=nodes.grep(Prism::InstanceVariableReadNode).select { _1.name==:@deadline }.map { _1.location.start_line }
    raise unless sites==[159]
    {edges:,roots:,states:,sites:,obligations:,after_only:states.select { _1.first==:remaining_time }==[[:remaining_time,:after]]}
  end
end
