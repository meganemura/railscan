require_relative "../relation_probe"
{limit: 1, offset: 0, distinct: true}.each do |method, arg|
  scope = Volume.all
  spawned = scope.public_send(method, arg)
  raise unless spawned.class == scope.class && !spawned.equal?(scope)
  raise unless scope.public_send("#{method}!", arg).equal?(scope)
end
raise unless Volume.limit(1).first.nil?
Volume.create!
scope = Volume.where(id: 1)
raise unless scope.count == 1
Volume.delete_all
raise unless scope.order(:id).offset(0).pick(:id).nil?
raise unless Volume.all.merge!(-> { :other }) == :other
