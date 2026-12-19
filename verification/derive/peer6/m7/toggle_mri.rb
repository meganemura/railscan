require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:lamps){|t|t.boolean :lit,default:false}
end
class Lamp < ActiveRecord::Base
  attr_accessor :mode
  before_update { throw :abort if mode==:abort }
  after_update { raise ActiveRecord::Rollback if mode==:rollback }
end
outcomes = %i[normal abort rollback].map do |mode|
  x = Lamp.create!
  x.mode = mode
  [mode,x.toggle!(:lit),x.lit,x.reload.lit]
end
p outcomes
raise unless outcomes.map{|r|r[1]}==[true,false,nil]
raise unless outcomes.last.drop(2)==[true,false]
