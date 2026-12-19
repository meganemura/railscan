def walk(index,k,seen=[])
  return [] unless k && index.key?(k)
  raise if seen.include?(k)
  r=index.fetch(k)
  sub=->(n){walk(index,n,seen+[k])}
  r.fetch("prepends").flat_map(&sub)+[k]+r.fetch("includes").flat_map(&sub)+sub.call(r["superclass"])
end
