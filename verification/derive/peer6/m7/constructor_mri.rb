require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose=false
ActiveRecord::Schema.define do
  create_table(:shelves){|t|t.integer :item_id;t.string :item_type;t.integer :label_id}
  create_table(:labels){|t|t.string :name;t.integer :shelf_id}
end
class Label < ActiveRecord::Base
  validates :name,presence:true
end
class Shelf < ActiveRecord::Base
  belongs_to :label,optional:true
  has_one :badge,class_name:"Label"
  delegated_type :item,types:%w[Label],optional:true
end
s=Shelf.create!(item_type:"Label")
raise if s.respond_to?(:create_item) || s.respond_to?(:create_item!)
seen=nil
x=s.build_item{raise "delegated builder forwarded a block"}
raise unless x.is_a?(Label) && s.item.equal?(x)
%i[label badge].each do |role|
  %w[build_%s create_%s create_%s!].each do |fmt|
    method=fmt%role
    x=s.public_send(method){|r|seen=r;r.name="ok";:ignored}
    raise unless Label===x && x.equal?(seen) && x.name=="ok"
    sentinel=s.public_send(method){break :escaped}
    raise unless sentinel==:escaped
  end
  x=s.public_send("create_#{role}"){|r|seen=r}
  raise unless x.equal?(seen) && !x.persisted?
  begin
    s.public_send("create_#{role}!")
    raise "invalid record saved"
  rescue ActiveRecord::RecordInvalid
  end
end
puts "ActiveRecord #{ActiveRecord.version} normal, invalid, escape and delegation controls passed"
class Label
  after_save { self.name=nil if name=="clear" }
end
item=s.build_label(name:"clear")
raise unless item.id.nil? && item.name
item.save!
raise unless item.persisted? && item.name.nil?
raise unless item.reload.name=="clear"
item.public_send(:name=,nil)
raise unless s.label.name.nil?
puts "save callback and alias invalidate the observation"
