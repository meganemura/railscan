require "active_record"
require "sqlite3"
require "json"
raise unless ActiveRecord.version.to_s == "8.1.4.1"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
db = ActiveRecord::Base.connection
db.create_table(:owners) { |t| t.boolean :visible, default: true }
db.create_table(:items) do |t|
  t.integer :owner_id
  t.integer :visits, default: 0
  t.boolean :active, default: false
  t.string :label, null: false, default: "x"
  t.string :note
  t.integer :status, null: false, default: 0
end
class Owner < ActiveRecord::Base
  default_scope { where(visible: true) }
  has_many :items, inverse_of: :owner
  has_one :item
end
class Item < ActiveRecord::Base
  belongs_to :owner, optional: false
  belongs_to :maybe, class_name: "Owner", foreign_key: :owner_id, optional: true
  enum :status, { ready: 0 }
end
class PartialItem < ActiveRecord::Base
  self.table_name = "items"
  self.ignored_columns = ["note"]
end
class CustomItem < Item
  attribute :label, :integer
end
checks = {}
check = ->(name,actual,expected) do
  raise "#{name}: #{actual.inspect}" unless actual == expected
  checks[name] = true
end
o = Owner.create!
i = Item.create!(owner: o)
check[:required,Item.new.owner,nil]
check[:optional,Item.new.maybe,nil]
check[:dangling,Item.new(owner_id: 999).owner,nil]
hidden = Owner.create!(visible: false)
j = Item.create!(owner: hidden)
check[:scope,j.reload.owner,nil]
check[:unscoped,Owner.unscoped.find(hidden.id),hidden]
check[:proxy,o.items.is_a?(ActiveRecord::Associations::CollectionProxy),true]
o.items.load
check[:missing_array,o.items.find([999]),[nil]]
check[:missing_single,(o.items.find(999) rescue $!.class),ActiveRecord::RecordNotFound]
check[:mixed_array,(o.items.find([i.id,999]) rescue $!.class),ActiveRecord::RecordNotFound]
check[:mixed_args,(o.items.find(i.id,999) rescue $!.class),ActiveRecord::RecordNotFound]
check[:present_array,o.items.find([i.id]),[i]]
check[:one,o.item,i]
check[:replace,o.items.replace([i]).class,Array]
check[:ids,o.method(:item_ids=).call([i.id]),[i]]
check[:default,i.label,"x"]
check[:nullable,i.note,nil]
check[:writer,i.public_send(:label=,"abc"),"abc"]
check[:nullable_writer,i.public_send(:note=,nil),nil]
i.label = nil
check[:dirty,[i.persisted?,i.label],[true,nil]]
check[:failed_create,Item.create(label: nil).label,nil]
check[:failed_find_create,Item.find_or_create_by(owner_id: nil, label: nil).label,nil]
check[:partial,(Item.select(:id).find(i.id).label rescue $!.class),ActiveModel::MissingAttributeError]
check[:ignored,PartialItem.find(i.id).respond_to?(:note),false]
check[:override,CustomItem.find(i.id).label.class,Integer]
check[:find_by,Item.find_by(note: nil).class,Item]
check[:miss,Item.find_by(note: "missing"),nil]
check[:bang,(Item.find_by!(note: "missing") rescue $!.class),ActiveRecord::RecordNotFound]
check[:find,Item.find(i.id),i]
%i[first last take].each { |k| check[k,[Item.none.public_send(k),Item.none.public_send(k,1)],[nil,[]]] }
check[:order,Item.where(note: nil).order(:id).is_a?(ActiveRecord::Relation),true]
check[:enum,i.reload.ready?,true]
Item.where(id: i.id).update_all("status = 97")
check[:unknown_enum,i.reload.status,nil]
check[:enum_pluck,Item.where(id: i.id).pluck(:status),[nil]]
check[:enum_batch,Item.order(:id).pluck(:status),[nil,"ready"]]
check[:group_min,Item.group(:owner_id).minimum(:id).class,Hash]
check[:group_max,Item.group(:owner_id).maximum(:id).class,Hash]
i.destroy!
check[:destroy,o.reload.item,nil]
require "active_support/core_ext/numeric/time"
deadline = 100.25 + 5.seconds
check[:duration,(deadline - 101.25).tap { |v| raise unless v.positive? }.class,ActiveSupport::Duration]
# Exercise the principal registry families with a fresh visible owner.
def expect(check,name,value,type)
  check[name,type === value,true]
end
q = Item.create!(owner: o)
Item.signed_id_verifier = ActiveSupport::MessageVerifier.new("fixture-only")
expect(check,:find_signed,Item.find_signed(q.signed_id),Item)
%i[first! last! take!].each { |m| expect(check,m,Item.public_send(m),Item) }
rel = ActiveRecord::Relation
{or: Item.all.or(Item.none),none: Item.none,where: Item.where(id:q.id),
 not: Item.where.not(id:q.id),missing: Item.where.missing(:owner),
 associated: Item.where.associated(:owner),rewhere: Item.rewhere(id:q.id),
 create_with: Item.create_with(note:"set"),reorder: Item.reorder(:id),
 select: Item.select(:id), group: Item.group(:owner_id)}.each { |k,v| expect(check,k,v,rel) }
%i[includes preload eager_load joins left_joins left_outer_joins].each do |k|
  expect(check,k,Item.public_send(k,:owner),rel)
end
check[:exists?,Item.exists?(id:q.id),true]
check[:destroy_by,Item.destroy_by(id:-1),[]]
check[:delete_by,Item.delete_by(id:-1),0]
%i[find_or_create_by find_or_create_by! find_or_initialize_by].each do |k|
  expect(check,k,Item.public_send(k,id:q.id),Item)
end
expect(check,:build,Item.all.build,Item)
expect(check,:create!,Item.create!(owner:o),Item)
%i[update update! update_columns].each { |k| check[k,q.public_send(k,note:"text"),true] }
check[:assign_attributes,q.assign_attributes(note:"next"),nil]
check[:update_column,q.update_column(:note,"s"),true]
%i[increment! decrement! increment decrement].each { |k| check[k,q.public_send(k,:visits),q] }
check[:toggle,q.toggle(:active),q]
check[:toggle!,q.toggle!(:active),true]
check[:pick,Item.where(id:q.id).pick(:id),q.id]
check[:sum,Item.where(id:q.id).sum(:id),q.id]
check[:average,Item.where(id:q.id).average(:id),q.id]
check[:calculate,Item.where(id:q.id).calculate(:maximum,:id),q.id]
puts "collection and enum probes: #{checks.size}"
puts JSON.generate(checks)
