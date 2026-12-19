class DispatchDeliveryController < ActionController::Base
  attr_reader :seen
  def data
    @seen = send_data("binary".b, type:"image/png", disposition:"inline")
  end
  def file
    @seen = send_file(__FILE__, type:"text/plain", disposition:"inline")
  end
end
%w[file data].each do |action|
  controller=DispatchDeliveryController.new
  controller.dispatch(action,ActionDispatch::Request.new(Rack::MockRequest.env_for("/")),ActionDispatch::Response.new)
  p [action,controller.seen.class]
  raise unless action=="data" ? String===controller.seen : String===controller.seen.body
end
class RollbackProbeJob < ActiveJob::Base
  before_enqueue { throw :abort if arguments.first==:abort }
  def perform(*) = nil
end
RollbackProbeJob.queue_adapter=:test
[false,true].each do |defer|
  RollbackProbeJob.enqueue_after_transaction_commit=defer
[:ok,:abort,:rollback].each do |event|
  result=Coupon.transaction do
    raise ActiveRecord::Rollback if event==:rollback
    RollbackProbeJob.perform_later(event)
  end
  p [defer,event,result.class,result.respond_to?(:successfully_enqueued?) && result.successfully_enqueued?]
  raise unless result.class=={ok:RollbackProbeJob,abort:(defer ? RollbackProbeJob : FalseClass),rollback:NilClass}.fetch(event)
end
end
customer=Customer.new
items=customer.comments
raise unless items.index_by(&:id).empty?
item=items.build
indexed=items.index_by(&:id)
raise unless indexed.key?(nil) && indexed[nil].equal?(item)
p [:built,indexed.keys]
