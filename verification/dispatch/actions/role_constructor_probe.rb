require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose=false
ActiveRecord::Schema.define do
  create_table(:cards){|t|t.string :item_type;t.integer :item_id}
  create_table(:notes){|t|t.string :title}
end
class Note < ActiveRecord::Base
end
class Card < ActiveRecord::Base
  delegated_type :item, types: %w[Note]
end
card=Card.new(item_type:"Note")
raise unless card.method(:build_item).parameters==[[:rest,:params]]
raise if card.respond_to?(:create_item,true) || card.respond_to?(:create_item!,true)
called=false
value=card.build_item(title:"x"){called=true}
raise unless !called && value.is_a?(Note) && value.equal?(card.item)
begin
  card.build_item({}, {})
  raise "unexpected success"
rescue ArgumentError
end
class Card
  def create_item
    :custom
  end
end
raise unless card.create_item==:custom && !card.respond_to?(:create_item!)
puts "rest signature, ignored block, constructor arity and custom definition checked"
