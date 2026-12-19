# frozen_string_literal: true

# The contract of a job's perform_later: Active Job's perform_later makes
# the job (or takes the one it is given) and gives what its enqueue gives,
# and enqueue gives the job where the adapter took it and false where it
# did not, as where a callback halted the enqueue or the adapter raised
# an EnqueueError. So a job class's perform_later gives the job or false,
# filled for each job class the booted app holds (the values of "jobs").
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; enqueued_jobs_conformance.rb runs the
# calls on the bundle's own Active Job.

require_relative "../../../contract"

module Contracts
  class EnqueuedJobs < Contract
    about "perform_later on a job class and enqueue on a job give the job, or false where the adapter did not take it."

    stands_on "activejob",
      "lib/active_job/enqueuing.rb" => [
        "ActiveJob::Enqueuing::ClassMethods#perform_later: job = job_or_instantiate(...)",
        "ActiveJob::Enqueuing::ClassMethods#perform_later: enqueue_result = job.enqueue",
        "ActiveJob::Enqueuing::ClassMethods#perform_later: yield job if block_given?",
        "ActiveJob::Enqueuing::ClassMethods#job_or_instantiate: args.first.is_a?(self) ? args.first : new(*args)",
        "ActiveJob::Enqueuing#enqueue: if successfully_enqueued?",
        "ActiveJob::Enqueuing#enqueue: self",
        "ActiveJob::Enqueuing#enqueue: false"
      ]
    at_run_time "successfully_enqueued? of the job", free: "enqueue gives self where it is truthy and false where it is not, whatever the adapter and the enqueue callbacks did"
    at_run_time "the class of the job job_or_instantiate gives", free: "it is the job passed first where that is an instance of the receiver, else what the receiver's new gives, an instance of the receiver"
    observed_by "enqueued_jobs_conformance"
    assumes "a job class answers perform_later, and a job answers enqueue, with Active Job's own defs; the gem withholds the type where the app holds another",
      "a job class's new gives an instance of that class, as Class#new does"

    # perform_later calls job_or_instantiate on the job class, which
    # calls new on it: a def of either the job's own object answers ahead
    # of Active Job's or Class's, as `def self.new` or a module the job
    # extends, can make another object, so it takes the type away.
    PERFORM_LATER = "(*untyped, **untyped) ?{ (::%{job}) -> untyped } -> (::%{job} | false)"
    ENQUEUE = "(?untyped options) -> (::%{job} | false)"
    ENQUEUE_BY = ["ActiveJob::Enqueuing#enqueue"].freeze

    gives "%{job}::<<self#perform_later", PERFORM_LATER, expands: "jobs", answered_by: "ActiveJob::Enqueuing::ClassMethods",
      by: ["ActiveJob::Enqueuing::ClassMethods#perform_later", "ActiveJob::Enqueuing::ClassMethods#job_or_instantiate", *ENQUEUE_BY],
      calls: ["%{job}::<<self#job_or_instantiate", "%{job}::<<self#new"]
    gives "%{job}#enqueue", ENQUEUE, expands: "jobs", answered_by: "ActiveJob::Enqueuing", by: ENQUEUE_BY

    # What each call of the conformance gives: the class of the value,
    # and whether it is the job the call made or was given.
    SEEN = { results: {
      taken: ["SigfactoryEnqueuedJob", true], given: ["SigfactoryEnqueuedJob", true], subclass_given: ["SigfactoryEnqueuedChildJob", true],
      refused: ["FalseClass", false], halted: ["FalseClass", false], skipped: ["FalseClass", false],
      enqueue_taken: ["SigfactoryEnqueuedJob", true], enqueue_halted: ["FalseClass", false], yielded: ["SigfactoryEnqueuedJob", true]
    } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.examples(_probe, _report) = nil
  end
end
