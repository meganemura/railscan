require "active_support"
require "active_support/current_attributes"
require "active_support/core_ext/object/blank"

class Frame < ActiveSupport::CurrentAttributes
  attribute :actor
end
Person=Struct.new(:items)
def outer(actor: Frame.actor)
  if actor.present?
    yield if block_given?
    inner
  else
    :skipped
  end
end
def inner(actor: Frame.actor)
  actor.items
end
def expect_nil_exit
  yield
  raise "unexpected return"
rescue NoMethodError => e
  raise unless e.name==:items && e.receiver.nil?
end
raise unless outer==:skipped
a=Person.new([1])
b=Person.new([2])
Frame.set(actor:a) do
  raise unless outer==[1]
  raise unless outer { Frame.actor=b }==[2]
  expect_nil_exit { outer { Frame.reset } }
end
expect_nil_exit { outer(actor:a) }
raise unless Frame.actor.nil?
puts "skipped, preserved, rebound, reset, explicit bypass OK"
