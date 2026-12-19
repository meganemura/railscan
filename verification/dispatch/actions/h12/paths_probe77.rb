require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
class Writer
  def value=(_)
    :other
  end
  def issue(blank)
    self.value = "replacement" if blank
  end
end
raise unless Writer.new.issue(true) == "replacement" && Writer.new.issue(false).nil?
raise unless ActiveRecord::Base.transaction { [1].each { false } } == [1]
raise unless ActiveRecord::Base.transaction { raise ActiveRecord::Rollback }.nil?
raise unless ActiveRecord::Base.transaction {
  ActiveRecord::Base.transaction { [1].each { false } }
} == [1]
