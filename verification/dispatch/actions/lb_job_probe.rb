require "active_support/all"
require "active_job"
require "active_job/arguments"
require "prism"
require "digest"
source=File.read(ARGV.fetch(0))
raise unless Digest::SHA256.hexdigest(source)=="bbf759e9663879005be67bb751dbdec9bf5dc12ca796e52b72bdcd82403437b9"
method=Prism.parse(source).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:perform}
class ReplayJob < ActiveJob::Base
  def deliver_message_notifications(message)
    (@seen||=[])<<message
  end
  attr_reader :seen
end
ReplayJob.class_eval(method.slice)
ActiveJob::Base.logger=nil
old=ReplayJob.new("legacy").serialize
current=ReplayJob.new(17).serialize
[old,current].each do |wire|
  job=ActiveJob::Base.deserialize(wire)
  result=job.perform_now
  raise unless result==wire["arguments"] && job.seen==result
end
raise unless ReplayJob.perform_now(:outside)==[:outside]
raise unless ReplayJob.perform_now==[]
puts "fresh, historical, direct and empty entries"
