require_relative "relation_probe"
s=Shelf.create!
2.times{s.volumes.create!}
raise unless Volume.none.update_all(shelf_id:nil)==0 && Volume.none.delete_all==0
raise unless s.volumes.delete_all(:nullify)==2 && Volume.count==2
raise unless Volume.all.update_all(shelf_id:s.id)==2
raise unless s.volumes.delete_all(:delete_all)==2 && Volume.count==0
begin
  Volume.none.update_all({})
  raise "expected empty update rejection"
rescue ArgumentError
end
begin
  s.volumes.delete_all(:invalid)
  raise "expected invalid dependency rejection"
rescue ArgumentError
end
