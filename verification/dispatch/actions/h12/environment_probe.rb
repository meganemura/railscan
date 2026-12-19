require "active_job"
require "active_support/environment_inquirer"
job = Class.new(ActiveJob::Base)
raise unless job.queue_as(:default).is_a?(String)
called = false
result = job.queue_as { called = true }
raise unless result.is_a?(Proc) && !called
def job.queue_name_from_part(*) = 1
raise unless job.queue_as(:default) == 1
env = ActiveSupport::EnvironmentInquirer.new("production")
raise unless env.production? && !env.development?
raise unless env.method(:production?).owner == ActiveSupport::EnvironmentInquirer
raise unless env.qa? == false
