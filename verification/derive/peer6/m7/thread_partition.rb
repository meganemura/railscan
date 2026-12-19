require "active_record"
require "json"
require "digest"
file="verification/targets/lobsters/app/models/comment.rb"
raise unless Digest::SHA256.file(file).hexdigest=="6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"
projection=File.readlines(file)[627].strip.match(/\Athreads.select\("([^"]+)"\)\z/)[1]
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:comments){|t|t.integer :story_id}
class CommentProbe < ActiveRecord::Base
  self.table_name="comments"
end
cases=[]
(0..5).each do |n|
  [1,2,3].repeated_permutation(n) do |ids|
    CommentProbe.delete_all
    CommentProbe.insert_all!(ids.map{|id|{story_id:id}}) unless ids.empty?
    xs=CommentProbe.select(projection).order(:id).to_a
    raise unless xs.map(&:story_id)==ids
    cases<<xs.map{|x|{id:x.id,story:x.story_id,width:x.thread_size}}
  end
end
p [cases.size,cases.sum(&:size)]
File.write(ARGV.fetch(0),JSON.generate(cases))
