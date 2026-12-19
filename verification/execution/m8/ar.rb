require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:items) { |t| t.integer :state, null:false, default:0; t.string :name, null:false; t.integer :parent_id; t.boolean :flag, default:false }
class Item < ActiveRecord::Base
  enum :state, %i[low high]
  belongs_to :parent, class_name:"Item", optional:true
  has_many :parts, class_name:"Item", foreign_key: :parent_id
  attr_accessor :rollback
  after_update { raise ActiveRecord::Rollback if rollback }
  scope :grouped, -> { group(:state) }
end
x=Item.create!(name:"a")
x.rollback=true
p [x.high!,x.state,Item.find(x.id).state]
p [Item.grouped.minimum(:id),Item.grouped.maximum(:id),Item.grouped.count]
p Item.new.name
class Item
  scope :truthy_scalar, -> { 7 }
end
p [Item.truthy_scalar, Item.where(id:1).truthy_scalar]
p [x.update!(name:"b"),x.reload.name]
x.rollback=true
p [:rollback,:update,x.update(name:"b"),:save,x.save,:save_bang,x.save!,:toggle,x.toggle!(:flag)] if Item.column_names.include?("flag")
p [:grouped_size,Item.grouped.size,Item.grouped.length]
