require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:samples){}
module Marker
 extend ActiveSupport::Concern
 included do
  after_initialize { @marker="set" }
 end
 attr_reader :marker
end
class Sample < ActiveRecord::Base
 include Marker
end
s=Sample.create!
values=[Sample.new,s,Sample.find(s.id),Sample.instantiate("id"=>s.id),Sample.allocate].map(&:marker)
raise unless values==["set"]*4+[nil]
p [ActiveRecord.version.to_s,values]
