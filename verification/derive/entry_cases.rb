# frozen_string_literal: true
class EntryBase < ActiveJob::Base
  def perform(value, flag)
    value
  end
end

class UntouchedJob < EntryBase
end

class LateJob < EntryBase
  around_perform do |job, body|
    job.arguments[0] = "late"
    body.call
  end
end

class OptionalJob < EntryBase
  before_perform do |job|
    job.arguments[0] = "late" if job.arguments[1]
  end
end

class NilJob < EntryBase
  before_perform do |job|
    job.arguments[0] = nil unless job.arguments[1]
  end
end

class RecoveryJob < EntryBase
  before_perform do |job|
    job.arguments[0] = job.arguments[0].to_s
  end
  before_perform do |job|
    job.arguments[0] = 7
  end
end

class AfterJob < EntryBase
  around_perform do |job, body|
    value = body.call
    job.arguments[0] = "after"
    value
  end
end

class UnknownJob < EntryBase
  before_perform do |job|
    job.arguments[0] = job.arguments[0].to_s
  end
end
