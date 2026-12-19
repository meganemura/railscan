require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:cards) { |t| t.references :content, polymorphic:true }
db.create_table(:articles)
db.create_table(:notes)
class Article < ActiveRecord::Base; end
class Note < ActiveRecord::Base; end
class Card < ActiveRecord::Base
  delegated_type :content, types:%w[Article Note]
  attr_accessor :swap
  after_create { self.content=Note.create! if swap }
end
a=Article.new
raise unless Card.create!(content:a).article.equal?(a)
b=Card.create!(content:Article.new,swap:true)
raise unless b.article.nil? && b.note.is_a?(Note)
p [ActiveRecord.version.to_s,b.content_type,b.article]
