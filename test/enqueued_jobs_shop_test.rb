# frozen_string_literal: true

# A job class the app defines gets perform_later and enqueue from the
# enqueued_jobs contract in its skeleton, and loses both where a module
# answers enqueue ahead of Active Job's def: perform_later gives what that
# enqueue gives. A job whose own object answers job_or_instantiate or new
# ahead of Active Job's and Class's loses perform_later: either can make
# another object, which perform_later enqueues and gives.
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
  ODD_JOBS = {
    "own_new_job" => "class OwnNewJob < ActiveJob::Base\n  def self.new(*args) = ReceiptJob.new(*args)\n  def perform = nil\nend\n",
    "singleton_new_job" => "class SingletonNewJob < ActiveJob::Base\n  class << self\n    def new(*args) = ReceiptJob.new(*args)\n  end\n\n  def perform = nil\nend\n",
    "own_instantiate_job" => "class OwnInstantiateJob < ActiveJob::Base\n  def self.job_or_instantiate(*args) = ReceiptJob.new(*args)\n  private_class_method :job_or_instantiate\n\n  def perform = nil\nend\n",
    "extended_job" => "module OtherMaker\n  def new(*args) = ReceiptJob.new(*args)\nend\n\nclass ExtendedJob < ActiveJob::Base\n  extend OtherMaker\n\n  def perform = nil\nend\n",
    "own_later_job" => "class OwnLaterJob < ActiveJob::Base\n  def self.perform_later(*args)\n    super\n    ReceiptJob.new(*args)\n  end\n\n  def perform = nil\nend\n",
    "later_base_job" => "class LaterBaseJob < ActiveJob::Base\n  def self.perform_later(*args) = ReceiptJob.new(*args)\nend\n",
    "inherited_later_job" => "class InheritedLaterJob < LaterBaseJob\n  def perform = nil\nend\n",
    "made_later_job" => "class MadeLaterJob < ActiveJob::Base\n  define_singleton_method(:perform_later) { |*args| ReceiptJob.new(*args) }\n\n  def perform = nil\nend\n"
  }.freeze

  def test_a_job_that_makes_another_object_leaves_perform_later_untyped
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/jobs"))
      File.write(File.join(dir, "app/jobs/receipt_job.rb"), RECEIPT_JOB)
      ODD_JOBS.each { |file, text| File.write(File.join(dir, "app/jobs/#{file}.rb"), text) }
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      # Only the jobs that make another object lose it.
      assert_includes File.read(File.join(dir, "sig/sigfactory/receipt_job.rbs")), "-> (::ReceiptJob | false)"
      _, out, = Shop.sigfactory(dir, "untyped")
      { "OwnNewJob" => "answers new ahead of OwnNewJob::<<self", "SingletonNewJob" => "answers new ahead of SingletonNewJob::<<self",
        "OwnInstantiateJob" => "answers job_or_instantiate ahead of OwnInstantiateJob::<<self", "ExtendedJob" => "answers new ahead of ExtendedJob::<<self",
        # A perform_later of the job's own object, or of its superclass's,
        # answers ahead of Active Job's, also where it calls super.
        "OwnLaterJob" => "OwnLaterJob answers the name ahead of ActiveJob::Enqueuing::ClassMethods",
        "InheritedLaterJob" => "LaterBaseJob answers the name ahead of ActiveJob::Enqueuing::ClassMethods",
        "MadeLaterJob" => "MadeLaterJob answers the name ahead of ActiveJob::Enqueuing::ClassMethods" }.each do |job, reason|
        skeleton = File.read(File.join(dir, "sig/sigfactory/#{ODD_JOBS.keys.find { _1.delete("_") == job.downcase }}.rbs"))
        refute_includes skeleton, "def self.perform_later: (*untyped, **untyped) ?{ (::#{job})", job
        assert_match(/#{job} method self\.perform_later: .*#{Regexp.escape(reason)}/, out)
      end
    end
  end
end
