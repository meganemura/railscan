require "active_job"
ActiveJob::Base.logger=nil
class DispatchProbeJob < ActiveJob::Base
  self.queue_adapter=:test
  before_enqueue { throw :abort if arguments.first==:stop }
  def perform(*) = nil
end
raise unless DispatchProbeJob.perform_later(:stop)==false
raise unless DispatchProbeJob===DispatchProbeJob.perform_later(:go)
raise unless DispatchProbeJob.queue_adapter.enqueued_jobs.size==1
puts "aborted false; accepted job"
