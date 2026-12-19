require_relative "positional_sources"
def origin(src)
  tree = Prism.parse(src)
  raise unless tree.success?
  path = []
  visit = lambda do |n|
    if Prism::CallNode === n && n.name==:sink
      x = n.arguments.arguments.first
      splat = Prism::SplatNode === x
      return PositionalSources.source(splat ? x.expression : x,path,"",{},splat)
    end
    path.push(n)
    n.compact_child_nodes.each { |child| r = visit.call(child); return r if r }
    path.pop
    nil
  end
  visit.call(tree.value)
end
raise unless origin('x = "a"; sink(x)').first==:assignment
raise if origin('x = "a"; x = 1 if flag; sink(x)')
raise if origin('x = "a"; x = nil; sink(x)')
raise unless origin('[["a"],[]].each { |xs| sink(*xs) }').first==:each
raise if origin('[["a"],[nil]].each { |xs| sink(*xs) }')
raise if origin('[["a"]].each { |xs| xs = nil; sink(*xs) }')
raise if origin('items.each { |x| sink(x) }')
raise if origin('x = users(:one).name; sink(x)')
