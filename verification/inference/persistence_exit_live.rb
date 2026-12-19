# frozen_string_literal: true
require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:records) { |t| t.string :label }
class Record < ActiveRecord::Base
  validates :label,presence:true
  before_save do
    raise ActiveRecord::Rollback if label == "rollback"
    throw :abort if label == "abort"
  end
end
cases = {"ok"=>true,"rollback"=>nil,"abort"=>ActiveRecord::RecordNotSaved,""=>ActiveRecord::RecordInvalid}
cases.each do |value,expected|
  record = Record.new(label:value)
  result = begin
    record.save!
  rescue ActiveRecord::RecordNotSaved,ActiveRecord::RecordInvalid => e
    e.class
  end
  raise [value,result].inspect unless result == expected
  p [value,result,record.persisted?]
end
raise unless Record.count == 1
