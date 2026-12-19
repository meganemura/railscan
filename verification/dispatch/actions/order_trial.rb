require "active_job"
ActiveJob::Base.logger = Logger.new(File::NULL)
class OuterDelivery < ActiveJob::Base
  around_perform do |job,continuation|
    @trace = [:parent]
    arg = job.arguments[0]
    job.arguments[0] = Coupon.find(arg) if Integer === arg
    @trace << job.arguments[0].id
    continuation.call
    @trace << :parent_exit
  end
  def perform(arg)
    @trace << arg.class.name
  end
  attr_reader :trace
end
class WrappedDelivery < OuterDelivery
  around_perform do |job,continuation|
    @trace << :child
    ActiveRecord::Base.uncached { continuation.call }
    @trace << :child_exit
  end
end
class ReplacedDelivery < WrappedDelivery
  around_perform do |job,continuation|
    job.arguments[0] = "late"
    continuation.call
  end
end
Coupon.transaction do
  row = Coupon.create!(code:"ORDER",percent:10)
  [row.id,row].product([WrappedDelivery,ReplacedDelivery]).each do |arg,klass|
    job = klass.new(arg)
    job.perform_now
    want = klass == WrappedDelivery ? "Coupon" : "String"
    raise job.trace.inspect unless job.trace == [:parent,row.id,:child,want,:child_exit,:parent_exit]
    p job.trace
  end
  raise ActiveRecord::Rollback
end
