# frozen_string_literal: true

# A job class the app defines gets perform_later and enqueue from the
# enqueued_jobs contract in its skeleton, and loses both where a module
# answers enqueue ahead of Active Job's def: perform_later gives what that
# enqueue gives.
require "test_helper"

class EnqueuedJobsShopTest < Minitest::Test
  RECEIPT_JOB = <<~SOURCE
    class ReceiptJob < ActiveJob::Base
      def perform(order_id) = order_id
    end
  SOURCE

  def test_a_job_of_the_app_answers_perform_later_with_itself_or_false
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/jobs"))
      File.write(File.join(dir, "app/jobs/receipt_job.rb"), RECEIPT_JOB)
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      facts = Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json"))
      assert_equal [{ "job" => "ReceiptJob" }], facts.expansions.fetch("jobs")
      skeleton = File.read(File.join(dir, "sig/sigfactory/receipt_job.rbs"))
      assert_includes skeleton, "def self.perform_later: (*untyped, **untyped) ?{ (::ReceiptJob) -> untyped } -> (::ReceiptJob | false)"
      assert_includes skeleton, "def enqueue: (?untyped options) -> (::ReceiptJob | false)"
    end
  end

  def test_a_module_ahead_of_enqueue_leaves_both_untyped
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/jobs"))
      File.write(File.join(dir, "app/jobs/receipt_job.rb"), RECEIPT_JOB)
      File.write(File.join(dir, "config/initializers/tagged_enqueue.rb"), <<~SOURCE)
        module TaggedEnqueue
          def enqueue(options = {}) = super
        end
        ActiveSupport.on_load(:active_job) { prepend TaggedEnqueue }
      SOURCE
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      skeleton = File.read(File.join(dir, "sig/sigfactory/receipt_job.rbs"))
      refute_includes skeleton, "(::ReceiptJob | false)"
      _, out, = Shop.sigfactory(dir, "untyped")
      assert_includes out, "ReceiptJob method self.perform_later: its type reads through `ReceiptJob#enqueue`"
    end
  end
end
