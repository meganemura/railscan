require "active_record"
require "digest"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:tag_filters){|t| t.bigint :tag_id,null:false}
class TagFilter < ActiveRecord::Base; end
class Draft
  attr_reader :id
  def initialize(id) = @id=id
end
src=File.read("#{ARGV.fetch(0)}/app/models/tag.rb")
raise unless Digest::SHA256.hexdigest(src)=="6279d68ff158e43adf37a2f6050c1d34b742552c3144c40d07de3cd9c786516f"
Draft.class_eval(src.lines[18]+src.lines[83..85].join)
TagFilter.create!(tag_id:1)
counts=TagFilter.group(:tag_id).count
raise unless counts=={1=>1}
[1,2].each do |id|
  tag=Draft.new(id)
  raise unless tag.filtered_count==counts[id].to_i
  tag.filtered_count=0
  raise unless tag.filtered_count==0
  tag.filtered_count="cached"
  raise unless tag.filtered_count=="cached"
end
puts "cold/hit/foreign write OK"
