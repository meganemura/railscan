require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter: "sqlite3",database: ":memory:")
db=ActiveRecord::Base.connection
db.create_table(:shelves)
db.create_table(:volumes){|t|t.integer :shelf_id}
class Shelf < ActiveRecord::Base
  has_many :volumes
end
class Volume < ActiveRecord::Base
end
proxy=Shelf.create!.volumes
[Volume.all,proxy,proxy.where(id:1)].each do |r|
  raise unless ActiveRecord::Relation === r.distinct && r.distinct.distinct_value
  result=r.limit(2)
  raise unless ActiveRecord::Relation === result && result.limit_value==2
  p [r.class.name,r.method(:limit).owner.name,result.class.name]
  raise if r.equal?(proxy) && result.is_a?(r.class)
end
require "active_support/core_ext/numeric/time"
%w[second minute hour day week fortnight].each do |name|
  alias_method=1.method(name)
  raise unless alias_method.original_name.to_s==name+"s"
  raise unless 1.public_send(name).instance_of?(ActiveSupport::Duration)
end
