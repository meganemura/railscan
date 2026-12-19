require_relative "dirty"
require "active_job"
require "active_job/queue_adapters/test_adapter"
require "logger"

raise unless ActiveJob::VERSION::STRING == "8.1.4.1"
ActiveJob::Base.logger = Logger.new(nil)
ActiveJob::Base.queue_adapter = :test
dir = ARGV.fetch(0)
root = "verification/targets/lobsters"
pins = JSON.load_file("#{dir}/lobsters.json").to_h { |path, sha, _| [path, sha] }
facts = JSON.load_file("#{dir}/dirty.json")
pin("#{root}/app/jobs/application_job.rb", "874037fd427cd38878a6540d53e6e8e20d7cb26e43974cbf9bf203fb9ca8a32b")
jobs = []
%w[Comment Story].each do |owner|
  path = "app/models/#{owner.underscore}.rb"
  tree = Prism.parse(pin("#{root}/#{path}", pins.fetch(path))).value
  c = tree.statements.body.find { |n| Prism::ClassNode === n && n.constant_path.slice == owner }
  method = c.body.body.grep(Prism::DefNode).select { |n| n.name.start_with?("enqueue_") }.fetch(0)
  body = method.body.body
  cond, call = case body
               in [Prism::IfNode => node]
                 raise if node.subsequent || node.statements.body.size != 1
                 [node.predicate, node.statements.body.first]
               in [Prism::UnlessNode => node, last]
                 raise unless node.statements.slice == "return" && !node.else_clause
                 [node.predicate, last]
               end
  raise unless Prism::ConstantReadNode === call.receiver && call.slice == "#{call.receiver.slice}.perform_later(self)"
  job = call.receiver.slice
  job_path = "app/jobs/#{job.underscore}.rb"
  sha = {"HotspotIndexJob"=>"7a8b5912100a64f6065db4d352d633b63ccd05505c19481c8a671304a4a9ccde",
         "SyncStoryTextJob"=>"9eeeb0a9c9ad5b2e6416e4b52d676ac3d12cd548dc1e33c8bec1e623f9afc075"}.fetch(job)
  raise unless pin("#{root}/#{job_path}", sha).start_with?("class #{job} < ApplicationJob\n")
  guards = cond.slice.split(" || ")
  raise unless guards.all? { |g| g == "previously_new_record?" || facts.any? { |f| f["owner"] == owner && f["name"] == g } }
  jobs << {owner:, job:, guards:, name: method.name.to_s, path:, line: method.location.start_line, sha: pins.fetch(path), job_path:, job_sha: sha}
  cls = Object.const_set(job, Class.new(ActiveJob::Base))
  klass = Object.const_get(owner)
  klass.class_eval(method.slice, path, method.location.start_line)
  obj = klass.new
  obj.extend(GlobalID::Identification)
  def obj.to_global_id; "gid://sample/model/1"; end
  guards.each { |g| obj.define_singleton_method(g) { false } }
  raise unless obj.public_send(method.name).nil?
  guards.each do |g|
    obj.define_singleton_method(g) { true }
    raise unless cls === obj.public_send(method.name)
    obj.define_singleton_method(g) { false }
  end
  cls.before_enqueue { throw :abort }
  obj.define_singleton_method(guards.last) { true }
  raise unless obj.public_send(method.name).equal?(false)
end
File.write("#{dir}/jobs.json", JSON.generate(jobs))
