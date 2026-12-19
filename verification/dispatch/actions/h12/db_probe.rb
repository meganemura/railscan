require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:entries){|t|t.integer :score,null:false;t.string :title;t.boolean :flag}
class Entry < ActiveRecord::Base; end
e=Entry.new
raise unless e.id_for_database.nil? && e.score_for_database.nil?
e.score="0042"
raise unless e.score_before_type_cast=="0042" && e.score_for_database==42
e.save!
raise unless e.id_for_database.is_a?(Integer)
raise unless Entry.select(:id).first.score_for_database.nil?
e.score="9"
raise unless e.score_for_database==9
e.score=2**100
begin
  e.score_for_database
  raise "range error expected"
rescue ActiveModel::RangeError
end
class OddEncoder < ActiveRecord::Type::Integer
  def serialize(value) = value.to_s
end
class Alternate < Entry
  attribute :score, OddEncoder.new
end
raise unless Alternate.new(score:7).score_for_database=="7"
e=Entry.new(title:42,flag:"0")
raise unless e.title_for_database=="42" && e.flag_for_database==false
e.flag=""
raise unless e.flag_for_database.nil?
puts "cast paths, partial read, exception and override checked"
