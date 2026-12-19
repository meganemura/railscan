require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:samples){|t|t.string :state}
class Sample < ActiveRecord::Base
  enum :state, {open:"open",closed:"closed"}
  attr_accessor :mode
  before_update { throw :abort if mode==:abort }
  after_update { raise ActiveRecord::Rollback if mode==:rollback }
end
[false,true].product([nil,:abort,:rollback]).each do |outer,mode|
  sample=Sample.create!(state:"open")
  sample.mode=mode
  action=-> { sample.closed! }
  result=begin
    outer ? Sample.transaction{action.call} : action.call
  rescue ActiveRecord::RecordNotSaved
    :raised
  end
  persisted=sample.reload.state
  p [outer,mode,result,persisted]
  raise unless result=={nil=>true,abort: :raised,rollback:nil}.fetch(mode)
  raise unless persisted==((mode.nil? || (outer && mode==:rollback)) ? "closed" : "open")
end
class OverrideSample < Sample
  def update!(_attrs) = :different
end
raise unless OverrideSample.new.closed! == :different
