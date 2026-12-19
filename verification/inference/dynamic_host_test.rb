# frozen_string_literal: true
require "factory_bot"
require_relative "dynamic_host"
calls = DynamicHost.trace { FactoryBot::StrategySyntaxMethodRegistrar.new(:research_probe).define_strategy_methods }
proof = DynamicHost.witness(calls) or raise
target = FactoryBot::Syntax::Methods
raise if DynamicHost.disjoint?("FactoryBot::SyntaxRunner",target)
raise if DynamicHost.disjoint?("singleton(::FactoryBot)",target)
raise unless DynamicHost.disjoint?("FactoryBot::Sequence",target)
class ProbeParent; end
raise unless DynamicHost.disjoint?("ProbeParent",target)
class ProbeChild < ProbeParent
  include FactoryBot::Syntax::Methods
end
raise if DynamicHost.disjoint?("ProbeParent",target)
puts JSON.generate(proof)
