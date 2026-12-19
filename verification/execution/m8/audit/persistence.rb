require_relative "../ar"
require "sigfactory/contracts"
require "sigfactory/registry"
include Sigfactory
rows=Contracts.read(File.read("main/lib/sigfactory/contracts.json")).select { _1.name.include?("record_persistence:") }.flat_map(&:typed)
[:save,:save!,:update,:update!,:toggle!,:high!].each do |k|
 item=Item.create!(name:"control")
 item.rollback=true
 args=case k
 when :toggle! then [:flag]
 when :update,:update! then [{name:"x"}]
 else []
 end
 item.name="changed"
 result=item.public_send(k,*args)
 raise k.to_s unless result.nil? && Item.find(item.id).name=="control"
 next if k==:high!
 raise k.to_s unless rows.find { _1.name==k.to_s }.type.end_with?("?")
end
puts "rollback 6/6"
