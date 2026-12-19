require "ripper"
require "json"
tree=Ripper.sexp(File.read("verification/targets/lobsters/app/models/search.rb"))
body=tree.fetch(1).fetch(0).fetch(3).fetch(1)
seen=Hash.new{|h,k|h[k]=[]}
def visit(node,&block)
  return unless Array===node
  yield node
  node.each{|child|visit(child,&block)}
end
names=body.filter_map{|d|d[1][1] if d.first==:def}
body.each do |n|
  next unless n.first==:command && n.dig(1,1)=="attr_reader"
  n.dig(2,1).each do |arg|
    raise unless arg.first==:symbol_literal
    field=arg.dig(1,1,1)
    names<<field
    seen["reads"]<<[field,"@#{field}"]
    seen["calls"]<<[field,"initialize"]
  end
end
body.each do |n|
  next unless n.first==:def
  name=n.dig(1,1)
  visit(n[3]) do |x|
    case x.first
    when :assign,:opassign
      next unless x.dig(1,0)==:var_field && x.dig(1,1,0)==:@ivar
      key=x.dig(1,1,1)
      seen["writes"]<<[key,name]
      seen["reads"]<<[name,key] if x.first==:opassign
    when :var_ref
      seen["reads"]<<[name,x.dig(1,1)] if x.dig(1,0)==:@ivar
    when :fcall,:vcall,:command
      target=x.dig(1,1)
      seen["calls"]<<[name,target] if names.include?(target)
    when :call
      next unless x[1].first==:var_ref && x[1][1][1]=="self"
      target=x[3][1]
      seen["calls"]<<[name,target] if names.include?(target)
    end
  end
end
seen["calls"].concat([%w[invalid_because invalid],%w[results invalid],%w[results initialize]])
data=JSON.load_file("#{ARGV.first}/effects_graph.json")
seen.each do |k,edges|
  actual=data.fetch(k)
  raise [k,actual-edges,edges-actual].inspect unless actual.sort==edges.uniq.sort
end
raise unless seen.keys.sort==%w[calls reads writes]
