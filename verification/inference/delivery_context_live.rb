# frozen_string_literal: true
require "active_record"
require "sqlite3"
require "active_job"
require "globalid"
GlobalID.app = "delivery-replay"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:posts)
class Post < ActiveRecord::Base
  include GlobalID::Identification
end
class Mirror
  def self.copy(record)
    record.class
  end
end
class MirrorJob < ActiveJob::Base
  def perform(record)
    Mirror.copy(record)
  end
end
ActiveJob::Base.logger = nil
post = Post.create!
wire = JSON.generate(MirrorJob.new(post).serialize)
deliver = -> { ActiveJob::Base.execute(JSON.parse(wire)) }
raise unless deliver.call == Post
raise unless MirrorJob.new.perform(nil) == NilClass
post.destroy!
begin
  deliver.call
  raise "missing record reached perform"
rescue ActiveJob::DeserializationError => e
  raise unless e.cause.is_a?(ActiveRecord::RecordNotFound)
  puts "Post via GlobalID; NilClass via direct; deleted before delivery raises"
end
