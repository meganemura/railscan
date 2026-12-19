require "active_record"
require "active_support/rescuable"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:entries)
class Entry < ActiveRecord::Base
  scope :gate, ->(accept, seen) {
    seen<<[self.class.name,method(:raise).owner.name]
    raise ArgumentError unless accept
    where(id:1)
  }
end
class ParentJob
  include ActiveSupport::Rescuable
  attr_reader :seen
  rescue_from(StandardError) do |error|
    @seen=[self.class.name,method(:raise).owner.name]
    raise error
  end
end
class OtherJob < ParentJob
  def raise(*) = :continued
end
def outcome
  yield
  :normal
rescue StandardError
  :raised
end
jobs=[ParentJob,OtherJob].map do |type|
  instance=type.new
  [outcome{instance.rescue_with_handler(ArgumentError.new)},instance.seen]
end
raise unless jobs.map(&:first)==[:raised,:normal]
seen=[]
paths=[Entry,Entry.where(id:2)].flat_map do |receiver|
  [true,false].map{|ok|outcome{receiver.gate(ok,seen)}}
end
raise unless paths==[:normal,:raised,:normal,:raised] && seen.all?{|x|x.first.include?("Relation")}
p [ActiveRecord::VERSION::STRING,jobs,paths,seen.uniq]
