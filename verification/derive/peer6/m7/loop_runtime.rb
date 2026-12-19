require "active_support"
require "action_controller"
require "action_view"
require "action_mailer"
require "action_cable"
require "action_cable/connection/test_case"
require "action_cable/channel/test_case"
require "action_mailer/test_case"
require "action_view/test_case"
require "action_controller/test_case"
class GuardMailer < ActionMailer::Base; end
class GuardConnection < ActionCable::Connection::Base; end
class GuardChannel < ActionCable::Channel::Base; end
module GuardHelper; end
class GuardController < ActionController::Metal; end
[
 [ActionMailer::TestCase,:mailer,GuardMailer],
 [ActionCable::Connection::TestCase,:connection,GuardConnection],
 [ActionCable::Channel::TestCase,:channel,GuardChannel],
 [ActionView::TestCase,:helper_class,GuardHelper],
 [ActionController::TestCase,:controller_class,GuardController]
].each do |owner,suffix,target|
  method=owner.method("determine_default_#{suffix}")
  raise unless method.owner.name=="#{owner.name}::Behavior::ClassMethods" && method.arity==1
  inner=owner.method(:determine_constant_from_test_name)
  raise unless inner.owner.equal?(ActiveSupport::Testing::ConstantLookup::ClassMethods)
  raise unless method.call(target.name+"Test").equal?(target)
  raise unless method.call(target.name+"Test::AbsentProbe").equal?(target)
  expected={mailer: ActionMailer::NonInferrableMailerError,
            connection: ActionCable::Connection::NonInferrableConnectionError,
            channel: ActionCable::Channel::NonInferrableChannelError}[suffix]
  ["AbsentProbe", "StringTest", ""].each do |arg|
    begin
      v=method.call(arg)
      raise "expected exception or nil" unless !expected && v.nil?
    rescue StandardError => e
      raise unless expected && e.instance_of?(expected)
    end
  end
  p [owner.name,method.owner.name,method.source_location.last,expected&.name]
end

# Synthetic same-name method with two evaluations, isolated subclass only.
class RepeatedLookupProbe < ActionView::TestCase
  def self.described_class
    @values.shift
  end

  def self.values=(values)
    @values=values
  end

  def self.determine_constant_from_test_name(_name)
    described_class if yield(described_class)
  end
end
def exact_lookup?(klass)
  impl=klass.method(:determine_constant_from_test_name)
  expected=ActiveSupport::Testing::ConstantLookup::ClassMethods
  impl.owner.equal?(expected) && impl.original_name==:determine_constant_from_test_name &&
    impl.source_location==expected.instance_method(:determine_constant_from_test_name).source_location &&
    impl.arity==1
end
raise unless exact_lookup?(ActionView::TestCase)
raise if exact_lookup?(RepeatedLookupProbe)
raise unless RepeatedLookupProbe.method(:determine_default_helper_class).owner.equal?(
  ActionView::TestCase.method(:determine_default_helper_class).owner)
[[Enumerable,:changed],[Enumerable,Comparable],[Enumerable,String],[Enumerable,nil]].each do |a,b|
  RepeatedLookupProbe.values=[a,b]
  result=RepeatedLookupProbe.determine_default_helper_class("ignored")
  raise unless result.equal?(b)
end
