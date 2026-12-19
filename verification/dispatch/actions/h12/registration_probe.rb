require "active_record"
parent = Class.new(ActiveRecord::Base)
child = Class.new(parent)
calls = []
%i[validate before_validation after_validation after_create before_save around_update].each do |name|
  result = parent.public_send(name) { calls << name }
  raise [name, result.class].inspect unless result.is_a?(Array) && result == [parent, child]
end
raise unless calls.empty?
def child.set_callback(*) = :custom
raise unless child.validate { calls << :custom } == :custom && calls.empty?
