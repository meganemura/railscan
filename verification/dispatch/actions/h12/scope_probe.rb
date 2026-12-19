require_relative "../relation_probe"
s=Shelf.create!
left=Volume.all
right=Shelf.where(id:s.id)
raise unless left.merge(right).instance_of?(left.class)
raise unless left.merge([])==[]
raise unless left.merge(-> { 41 })==41
proxy=s.volumes
inner=proxy.where(id:1)
raise unless inner.scoping { Volume.all }.model==Volume
[proxy,inner,left].each do |r|
  result=r.merge(right)
  p [r.class.name,r.method(:merge).owner.name,result.class.name]
end
plain=Volume.all
def plain.merge(*) = :other
raise unless plain.merge(right)==:other
