# frozen_string_literal: true
require_relative "delivery_state"
ENV["REUSE_JOBS"] = "1"
Dir.mktmpdir do |tmp|
  root = File.join(tmp,"fixed")
  FileUtils.cp_r(ARGV.fetch(0),root)
  flow = DeliveryState.new(root,controllers:true)
  view = flow.job_view(true)
  raise unless view.equal?(flow.job_view(true))
  raise if view.equal?(flow.job_view(false))
  path = File.join(root,".sigfactory/facts.json")
  File.open(path,"a") { _1.write(" ") }
  begin
    flow.job_view(true)
    raise "stale facts accepted"
  rescue RuntimeError => e
    raise unless e.message == "changed input during inference"
  end
end
