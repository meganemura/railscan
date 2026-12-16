# frozen_string_literal: true

# A receiver can stay nil after a successful send. A temporary mock can
# disappear before the next example and leave the boot facts unchanged.
require "rspec/expectations"
include RSpec::Matchers
require "rspec/mocks/standalone"

RSpec::Mocks.configuration.allow_message_expectations_on_nil = true

def price(item)
  expect(item.description).to eq "box"
  item.price
rescue NoMethodError => error
  error.name
end

raise unless price(Struct.new(:description, :price).new("box", 3)) == 3
raise unless price(nil) == :description
RSpec::Mocks.with_temporary_scope do
  allow(nil).to receive(:description).and_return("box")
  raise unless price(nil) == :price
end
raise unless price(nil) == :description
