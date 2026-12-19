# frozen_string_literal: true
require "json"
require "digest"
require "prism"
require "active_job"
abort unless ENV["RAILS_ENV"] == "test" && ENV["DATABASE_URL"] == "sqlite3::memory:"
require File.expand_path("config/environment")
abort unless ActiveRecord::Base.connection_db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
ActiveJob::Base.logger = nil
require_relative "entry_cases"
path = File.expand_path("entry_cases.rb",__dir__)
ast = Prism.parse_file(path)
raise unless ast.success?
def lower(call)
  b = call.block
  body = b.body.body.map(&:slice)
  params = b.parameters.slice
  if call.name == :around_perform && params == "|job, body|"
    return ["keep",""] if body == ["value = body.call",'job.arguments[0] = "after"',"value"]
    raise unless body.length == 2 && body.last == "body.call"
  else
    raise unless call.name == :before_perform && params == "|job|" && body.one?
  end
  case body.first
  when 'job.arguments[0] = "late"' then ["assign","::String"]
  when 'job.arguments[0] = "late" if job.arguments[1]' then ["maybe","::String"]
  when "job.arguments[0] = nil unless job.arguments[1]" then ["maybe","nil"]
  when "job.arguments[0] = 7" then ["assign","::Integer"]
  when "job.arguments[0] = job.arguments[0].to_s" then ["opaque",""]
  else raise "not a recognized, single-continuation hook"
  end
end

def chain(job)
  job._perform_callbacks.map do |cb|
    raise unless cb.filter.is_a?(Proc)
    file,line = cb.filter.source_location
    [cb.kind.to_s,file,line,Digest::SHA256.file(file).hexdigest]
  end
end

base = ast.value.statements.body.first
method = base.body.body.first
raise unless method.name == :perform && method.body.slice == "value" &&
  method.parameters.slice == "value, flag"
out = ARGV.fetch(0)
lookup = Coupon.instance_method(:to_s)
sample = Coupon.new
File.write("#{out}/lookup.json",JSON.generate({owner:lookup.owner.name,source:lookup.source_location,
  ordinary:lookup.bind(sample) == Kernel.instance_method(:to_s).bind(sample),
  singleton_owner:sample.method(:to_s).owner.name}))
snapshot = ast.value.statements.body.drop(1).map do |cls|
  job = cls.constant_path.slice.constantize
  raise unless job.superclass == EntryBase && job.instance_method(:perform).owner == EntryBase &&
    job.instance_method(:perform).source_location == [path,method.location.start_line]
  calls = cls.body&.body || []
  expected = calls.map do |call|
    [call.name.to_s.delete_suffix("_perform"),path,call.block.location.start_line,Digest::SHA256.file(path).hexdigest]
  end
  raise "chain mismatch" unless chain(job) == expected
  steps = calls.map do |call|
    kind,value = lower(call)
    {kind:kind,value:value}
  end
  {owner:job.name,chain:expected,hooks:steps,initial:["::Coupon"],perform:method.location.start_line,
   source:Digest::SHA256.file(path).hexdigest}
end
File.write("#{out}/requests.json",JSON.pretty_generate(snapshot))
results = snapshot.map do |row|
  job = row[:owner].constantize
  [true,false].map do |flag|
    value = job.perform_now(Coupon.new,flag)
    value.nil? ? "nil" : "::#{value.class.name}"
  end
end
File.write("#{out}/observed.json",JSON.pretty_generate(results))
# Only the synthetic class changes, after the first snapshot.
LateJob.around_perform do |job,body|
  job.arguments[0] = 7
  body.call
end
File.write("#{out}/later.json",JSON.generate(snapshot.to_h { |row| [row[:owner],chain(row[:owner].constantize)] }))
stale = snapshot.select { chain(_1[:owner].constantize) != _1[:chain] }
raise unless stale.map { _1[:owner] } == ["LateJob"] && LateJob.perform_now(Coupon.new,true) == 7
File.write("#{out}/stale.json",JSON.generate(stale.map { _1[:owner] }))
