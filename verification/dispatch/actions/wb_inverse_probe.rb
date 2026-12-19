require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:folders)
db.create_table(:cards){|t| t.references :folder; t.references :content,polymorphic:true}
db.create_table(:articles){|t| t.string :title}
db.create_table(:notes)
class Folder < ActiveRecord::Base
  has_many :cards
end
class Card < ActiveRecord::Base
  belongs_to :folder
  delegated_type :content, types:%w[Article Note]
end
class Article < ActiveRecord::Base
  has_one :card, as: :content, inverse_of: :content, touch:true
end
class Note < ActiveRecord::Base; end

[false,true].product([false,true]).each do |preload,edit|
  f=Folder.create!
  a=Article.new
  raise if preload && a.card
  c=f.cards.create!(content:a)
  raise unless c.article.equal?(a)
  a.update!(title:"edited") if edit
  cached=a.association(:card).loaded?
  before=a.card
  after=a.reload.card
  raise unless after==c
  p [preload,edit,cached,before==c,after==c]
end
f=Folder.create!
a=Article.create!
raise if a.card
c=f.cards.create!(content:Article.find(a.id))
raise unless a.card.nil? && a.reload.card==c
cached=a.card
c.update!(content:Note.create!)
raise unless a.card==cached && a.reload.card.nil?
raise unless c.article.nil?
f=Folder.create!
a=Article.create!
c=f.cards.create!(content:a)
raise unless f.cards.articles.map(&:article)==[a]
a.delete
raise unless f.cards.articles.map(&:article)==[nil]
p [ActiveRecord.version.to_s,:negative_cache,:stale_positive,:dangling_scope]
# Even when all targets exist at query time, lazy lookup occurs after earlier yields.
f=Folder.create!
items=2.times.map { f.cards.create!(content:Article.new) }
scope=f.cards.articles.order(:id).load
raise if scope.last.association(:content).loaded?
seen=[]
scope.each do |row|
  seen<<row.article&.id
  items.last.article.delete if seen.size==1
end
raise unless seen.first && seen.last.nil?
p :lost_between_yields
