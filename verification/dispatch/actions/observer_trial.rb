require "active_job"
require "json"
ActiveJob::Base.logger = Logger.new(File::NULL)
class ObservedJob < ActiveJob::Base
  attr_reader :entered
  around_perform do |job, proceed|
    model, selector = job.class.boundary
    raw = job.arguments.first
    item = raw.is_a?(Integer) ? model.find(raw) : raw
    job.arguments[0] = item
    observe(item.public_send(selector))
    proceed.call
  end
  def observe(_); end
  def perform(item)
    @entered = true
    item.class.name
  end
end
class KeyJob < ObservedJob
  def self.boundary = [Coupon,:id]
end
class NameJob < ObservedJob
  def self.boundary = [Coupon,:code]
end
class Duck
  def id = 1
  def code = "ok"
end
class LateJob < KeyJob
  around_perform do |job, proceed|
    job.arguments[0] = "replaced"
    proceed.call
  end
end
rows = []
Coupon.transaction do
  model = Coupon.create!(code:"BOUNDARY",percent:10)
  missing = Coupon.maximum(:id) + 1
  [KeyJob,NameJob].each do |klass|
    [[model.id,"Coupon"],[model,"Coupon"],[missing,"ActiveRecord::RecordNotFound"],
     ["input","NoMethodError"],[Duck.new,"Duck"]].each do |input,want|
      job = klass.new(input)
      got = begin
        job.perform_now
      rescue NoMethodError,ActiveRecord::RecordNotFound => e
        e.class.name
      end
      raise [klass.name,want,got].inspect unless got == want && !!job.entered == %w[Coupon Duck].include?(want)
      rows << [klass.name,input.class.name,got,!!job.entered]
    end
  end
  raise unless LateJob.perform_now(model.id) == "String"
  raise ActiveRecord::Rollback
end
puts JSON.generate(rows)
