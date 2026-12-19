require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:entries) { _1.string :text }
class Entry < ActiveRecord::Base; end
class Result
  attr_accessor :mode
  def initialize(mode)
    @mode=mode
  end
  def results
    @results ||= if mode==:topics
      Entry.none
    else
      Entry.all
    end
  end
end
Entry.create!(text:"present")
result=Result.new(:topics)
raise unless result.results.map(&:absent)==[]
raise unless result.results.each { raise "unexpected" }==[]
raise unless result.results
other=Result.new(:other)
other.results.load
other.mode=:topics
begin
  other.results.map(&:absent)
  raise "stale memo did not dispatch"
rescue NoMethodError => e
  raise unless e.name==:absent
end
puts "none truthy, map and each skip, mode switch breaks memo correlation"
