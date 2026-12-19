require "active_job"
ActiveJob::Base.logger=nil
ActiveJob::Base.queue_adapter=:test
class ExampleDispatchJob < ActiveJob::Base
  before_enqueue { throw :abort if arguments.first==:stop }
  def perform(*) = nil
end
job=ExampleDispatchJob.new(:go)
raise unless job.set(queue: :other).equal?(job)
raise unless ExampleDispatchJob.perform_later(job).equal?(job)
configured=ExampleDispatchJob.set(queue: :other)
raise unless configured.is_a?(ActiveJob::ConfiguredJob)
raise unless configured.perform_later(:go).is_a?(ExampleDispatchJob)
raise unless configured.perform_later(:stop)==false && ExampleDispatchJob.perform_later(:stop)==false
raise unless ActiveJob.perform_all_later([ExampleDispatchJob.new]).nil?
class OtherDispatchJob < ExampleDispatchJob
  def enqueue(*) = :alternate
end
raise unless OtherDispatchJob.perform_later==:alternate && OtherDispatchJob.set(queue: :q).perform_later==:alternate
puts "instance identity, configured, reuse, abort, bulk, enqueue override OK"
