require "json"
require "digest"
def read(path,peer=false)
  lines=File.readlines(path,chomp:true)
  raise if peer && lines.shift.split("\t")!=%w[owner singleton name slot type]
  table=lines.to_h do |line|
    o,k,n,s,t=line.split("\t",5)
    s=s=="return" ? "result" : "param:"+s if peer
    [[o,k,n,s],t]
  end
  raise unless table.size==943 && lines.size==943
  table
end
base,local,peer,out=ARGV
raise unless Digest::SHA256.file(peer).hexdigest=="da786fe0a56f46320590b192d7f5957abd6be09c8f38cb520bfe9e4d463d76e2"
a,b,c=read(base),read(local),read(peer,true)
raise (a.keys-c.keys).take(3).inspect unless a.keys.sort==c.keys.sort && a.keys.sort==b.keys.sort
groups=Hash.new { |h,k| h[k]=[] }
a.each do |key,v|
  x,y=b.fetch(key),c.fetch(key)
  g=if v!="untyped"
    x==v && y==v ? :existing : :changed
  elsif x=="untyped"
    y=="untyped" ? :open : :peer
  elsif y=="untyped"
    :local
  else
    x==y ? :same : :different
  end
  groups[g] << [key,v,x,y]
end
File.write(out,JSON.pretty_generate(groups))
p groups.transform_values(&:size)
p groups[:different].take(3)
