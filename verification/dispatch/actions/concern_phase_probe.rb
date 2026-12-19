require "active_support"
require "active_support/concern"
m=Module.new.extend(ActiveSupport::Concern)
events=[]
register=-> {m.included{events<<self;17}}
raise unless register.call.is_a?(Proc) && register.call.nil? && events.empty?
begin
  m.included { :different }
  raise "expected multiple block rejection"
rescue ActiveSupport::Concern::MultipleIncludedBlocks
end
host=Class.new
host.include(m)
host.include(m)
raise unless events==[host]
other=Class.new
other.include(m)
raise unless events==[host,other]
empty=Module.new.extend(ActiveSupport::Concern)
raise unless empty.included.nil?
