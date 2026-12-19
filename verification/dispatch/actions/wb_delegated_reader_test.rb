require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:entries){|t|t.references :item,polymorphic:true}
db.create_table(:notes)
db.create_table(:pictures)
class Note < ActiveRecord::Base; end
class Picture < ActiveRecord::Base; end
class Entry < ActiveRecord::Base
  delegated_type :item,types:%w[Note]
end
note=Note.create!
e=Entry.create!(item:note)
raise unless e.reload.item==note
note.delete
raise unless e.reload.item.nil?
e.item=Picture.new
raise unless e.item.is_a?(Picture)
e.save!
raise unless e.reload.item.is_a?(Picture)
p [ActiveRecord.version.to_s,Entry.item_types,e.item.class]
