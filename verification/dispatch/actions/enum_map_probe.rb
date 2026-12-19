require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose=false
ActiveRecord::Schema.define do
  create_table(:owners)
  create_table(:entries){|t| t.integer :owner_id; t.integer :kind}
end
class Owner < ActiveRecord::Base
  has_many :entries
end
class Entry < ActiveRecord::Base
  enum :kind, %i[amber indigo]
end
r=Entry.all
c=Owner.new.entries
map=Entry.kinds
raise unless map.is_a?(ActiveSupport::HashWithIndifferentAccess) && map.frozen?
raise unless map.keys==%w[amber indigo] && [c,r].all?{|o|o.kinds.equal?(map)}
def r.kinds
  :shadow
end
raise unless r.kinds==:shadow && c.kinds.equal?(map) && Entry.kinds.equal?(map)
def Entry.kinds
  :replacement
end
raise unless r.kinds==:shadow && c.kinds==:replacement && Entry.all.kinds==:replacement
raise unless map.keys==%w[amber indigo]
puts "relation shadow, class replacement, retained map verified"
partial=Class.new(ActiveRecord::Base)
partial.table_name="entries"
begin
  partial.enum :kind, %i[amber first]
  raise "expected conflicting generated class method"
rescue ArgumentError => e
  raise unless e.message.include?("first")
end
raise unless partial.respond_to?(:kinds) && !partial.kinds.frozen?
partial.kinds[42]=3
raise unless partial.kinds.keys.include?(42)
puts "rescued macro failure leaves an editable map"
