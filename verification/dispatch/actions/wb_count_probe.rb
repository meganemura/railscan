require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:siblings) { |t| t.integer :group_id }
class Sibling < ActiveRecord::Base
  scope :positioned, -> { order(:id) }
end
rows=Sibling.all.positioned
raise unless rows.count==0
2.times { Sibling.create!(group_id:1) }
plain=rows.count
grouped=rows.group(:group_id).count
raise unless plain==2 && grouped=={1=>2}
raise unless (100*1.to_f/plain).is_a?(Float)
p [rows.class,rows.group(:group_id).class,plain,grouped]
