require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")

class TicketStub < ActiveRecord::Base
  attr_reader :before_repair
  before_save do
    @before_repair = [persisted?, label]
    self.label = "filled" if label.nil?
  end
end

TicketStub.connection.create_table(:ticket_stubs) { |t| t.string :label, null: false }
saved = TicketStub.create!(label: "old")
found = TicketStub.find(saved.id)
other = found
other.label = nil
raise unless found.persisted? && found.label.nil?
raise unless TicketStub.find(found.id).label == "old"
found.save!
raise unless found.before_repair == [true,nil]
raise unless found.reload.label == "filled"
puts "Alias, separate fetch, callback read and post-save reload matched"
