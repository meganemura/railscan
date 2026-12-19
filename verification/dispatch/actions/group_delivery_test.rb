require "active_record"
require "action_mailer"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:events) { |t| t.integer :bucket }
class Event < ActiveRecord::Base
end
[1,1,nil].each { |x| Event.create!(bucket:x) }
raise unless Event.count==3
raise unless Event.group(:bucket).count=={1=>2,nil=>1}
raise unless Event.group(:bucket).group_by(&:bucket).values.flatten.all?(Event)
raise unless Event.none.group(:bucket).first.nil?
class ScopedEvent < Event
  default_scope { group(:bucket) }
end
raise unless ScopedEvent.count.is_a?(Hash)
puts "group: scalar, nullable key, grouped rows, empty first, hidden group checked"

ActionMailer::Base.delivery_method=:test
ActionMailer::Base.perform_deliveries=false
class ExampleMailer < ActionMailer::Base
  def example
    mail(from:"from@example.invalid",to:"to@example.invalid",body:"test",subject:"test")
  end
end
class StoppedMailer < ExampleMailer
  before_deliver { throw :abort }
end
class HandledMailer < ExampleMailer
  rescue_from(RuntimeError) { |_| nil }
  before_deliver { raise "simulated" }
end
raise unless ExampleMailer.example.deliver_now.is_a?(Mail::Message)
raise unless StoppedMailer.example.deliver_now==false
raise unless HandledMailer.example.deliver_now.is_a?(RuntimeError)
raise unless ActionMailer::Base.deliveries.empty?
puts "delivery: disabled delivery, abort, handled exception checked"
