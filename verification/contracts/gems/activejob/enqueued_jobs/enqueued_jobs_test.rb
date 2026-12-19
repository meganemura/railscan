# frozen_string_literal: true

# What the enqueued job contract gives the gem: perform_later on a job
# class and enqueue on a job give the job or false, filled with each job
# class the booted app holds; it puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "enqueued_jobs"

class EnqueuedJobsTest < Minitest::Test
  include Contracts::ContractCase

  def test_the_gem_gets_the_job_or_false_for_each_job_class
    given = Contracts::EnqueuedJobs.gives
    assert_equal ["%{job}::<<self#perform_later", "%{job}#enqueue"], given.map { _1.fetch(:method) }
    assert(given.all? { _1.fetch(:expands) == "jobs" })
    assert(given.all? { _1.fetch(:type).end_with?("-> (::%{job} | false)") })
    assert_equal ["ActiveJob::Enqueuing::ClassMethods", "ActiveJob::Enqueuing"], given.map { _1.fetch(:answered_by) }
    # perform_later gives what enqueue gives, so a job whose enqueue is
    # another def loses both.
    assert(given.all? { _1.fetch(:by).include?("ActiveJob::Enqueuing#enqueue") })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("enqueued_jobs", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::EnqueuedJobs::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
