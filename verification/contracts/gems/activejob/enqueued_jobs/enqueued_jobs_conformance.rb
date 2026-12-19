# frozen_string_literal: true

# Calls perform_later and enqueue on the bundle's own Active Job, with an
# adapter of its own that takes a job or refuses it with an EnqueueError,
# a job whose before_enqueue callback halts, and one whose around_enqueue
# callback does not yield. It hands the contract the class of each value
# and whether it is the job. It also checks that each job class answers
# the names with the defs of the locked file. It loads no application.

require_relative "../../../conformance"

Contracts::Conformance.run("enqueued_jobs", application: false, plan: :required) do |check|
  require "active_job"

  ActiveJob::Base.logger = Logger.new(nil)
  adapter = Class.new(ActiveJob::QueueAdapters::AbstractAdapter) do
    attr_reader :jobs

    def self.name = "SigfactoryEnqueuedAdapter"

    def initialize = @jobs = []

    def enqueue(job)
      raise ActiveJob::EnqueueError, "refused" if job.arguments == ["refuse"]

      @jobs << job
    end

    def enqueue_at(job, _timestamp) = enqueue(job)
  end.new
  job = Class.new(ActiveJob::Base) do
    def self.name = "SigfactoryEnqueuedJob"
    def perform(*) = nil
  end
  job.queue_adapter = adapter
  Object.const_set(:SigfactoryEnqueuedJob, job)
  child = Class.new(job) { def self.name = "SigfactoryEnqueuedChildJob" }
  Object.const_set(:SigfactoryEnqueuedChildJob, child)
  halting = Class.new(job) do
    def self.name = "SigfactoryEnqueuedHaltingJob"
    before_enqueue { throw :abort }
  end
  skipping = Class.new(job) do
    def self.name = "SigfactoryEnqueuedSkippingJob"
    around_enqueue { |_job, _block| nil }
  end

  enqueuing = Gem.loaded_specs.fetch("activejob").full_gem_path + "/lib/active_job/enqueuing.rb"
  [job, child, halting, skipping].each do |klass|
    check.holds("#{klass.name} answers perform_later and enqueue with Enqueuing of the locked file") do
      later = klass.method(:perform_later)
      enqueue = klass.instance_method(:enqueue)
      later.owner == ActiveJob::Enqueuing::ClassMethods && File.realpath(later.source_location.first) == File.realpath(enqueuing) &&
        enqueue.owner == ActiveJob::Enqueuing && File.realpath(enqueue.source_location.first) == File.realpath(enqueuing)
    end
  end

  results = {}
  value = ->(label, result, made) { results[label] = [result.class.name, result.equal?(made) || (made.nil? && result.is_a?(ActiveJob::Base))] }
  check.observing do
    value.(:taken, job.perform_later("take"), nil)
    given = job.new("give")
    value.(:given, job.perform_later(given), given)
    given_child = child.new("give")
    value.(:subclass_given, job.perform_later(given_child), given_child)
    value.(:refused, job.perform_later("refuse"), nil)
    value.(:halted, halting.perform_later("halt"), nil)
    value.(:skipped, skipping.perform_later("skip"), nil)
    taken = job.new("take")
    value.(:enqueue_taken, taken.enqueue, taken)
    value.(:enqueue_halted, halting.new("halt").enqueue, nil)
    yielded = nil
    result = job.perform_later("yield") { yielded = _1 }
    value.(:yielded, yielded, result)
  end
  check.holds("every value is a job or false") { results.values.all? { |name, _| name == "FalseClass" || name.end_with?("Job") } }
  check.saw(results: results)
end
