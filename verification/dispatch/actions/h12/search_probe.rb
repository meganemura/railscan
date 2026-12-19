require "active_record"
require "active_support/core_ext/object/blank"
require "digest"
source=ARGV.fetch(0)
raise unless Digest::SHA256.file(source).hexdigest=="e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"
load File.expand_path(source)
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
%w[stories comments topics].each{|name|ActiveRecord::Base.connection.create_table(name){|t|t.integer :headline_id}}
class Story < ActiveRecord::Base; end
class Comment < ActiveRecord::Base; end
class Topic < ActiveRecord::Base; end
class SearchParser
  def parse(*) = [:term]
end
blank=Search.new({what:"stories"},nil)
raise unless blank.results.is_a?(ActiveRecord::Relation) && blank.results.map(&:headline_id).empty?
invalid=Search.new({what:"stories",q:"x"},nil)
invalid.invalid("invalid")
raise unless invalid.results.map(&:headline_id).empty?
valid=Search.new({what:"stories",q:"x"},nil)
# Model only the terminal Topic query, not the SQL execution.
def valid.perform_story_search! = [Topic.new(headline_id:42)]
raise unless valid.results.map(&:headline_id)==[42]
valid.results << Object.new
raise unless valid.what==:stories
begin
  valid.results.map(&:headline_id)
  raise "missing counterexample"
rescue NoMethodError => e
  raise unless e.name==:headline_id
end
puts "blank, invalid, modeled nonempty and mutation witness"
