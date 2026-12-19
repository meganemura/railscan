require "active_record"
def choose(value,authorized)
  if value=="admin" && !authorized
    "full"
  else
    value
  end
end
[nil,false,:symbol,123,Object.new].each { |v| raise unless choose(v,false).equal?(v) }
raise unless choose("admin",false)=="full"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:members)
db.create_table(:passes) { |t| t.integer :member_id; t.string :scope,null:false }
class Member < ActiveRecord::Base; end
class Pass < ActiveRecord::Base
  belongs_to :member
end
raise unless Pass.new.scope.nil?
row=Pass.create!(member:Member.create!,scope:"full")
rel=Pass.joins(:member).merge(Member.all)
raise unless rel.find_by(id:row.id).instance_of?(Pass) && rel.find_by(id:-1).nil?
raise unless Pass.where(id:row.id).update_all(scope:"full")==1
