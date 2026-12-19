require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items)
class Item < ActiveRecord::Base; end
item = Item.new
raise unless item.transaction { next true if item.new_record?; [] } == true
raise unless item.transaction { raise ActiveRecord::Rollback }.nil?
class StandIn
  attr_accessor :topic
  def subhead? = !!topic && topic.headline_id != 1
  def read
    was_headline = !subhead?
    was_headline ? topic.stories : []
    yield if block_given?
    topic
  end
end
s = StandIn.new
begin
  s.read
  raise
rescue NoMethodError => e
  raise unless e.name==:stories && e.receiver.nil?
end
[1,2].each do |id|
  s.topic = Struct.new(:headline_id,:stories).new(id,[])
  raise unless s.read.equal?(s.topic)
  raise unless s.read { s.topic=nil }.nil?
end
