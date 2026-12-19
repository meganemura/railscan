require "open3"
require "json"
gem "rack","3.2.9"
require "rack/events"
require "rack/mock_request"

report = JSON.parse(File.read(ARGV.fetch(0)))
ids = %w[get post put patch delete head options].map { |m| "::Rack::MockRequest##{m}" }
ids << "::Rack::Events::Abstract#on_start"
data = ids.map do |id|
  raise unless report.fetch("answers").fetch(id)
  JSON.generate(report.fetch("pairs").fetch(id).fetch("actual"))+"\n"
end.join
out,status = Open3.capture2("lean","--run","GemFixture.lean",stdin_data:data)
abort out unless status.success?
observed = out.lines.map { |l| JSON.parse(l) }
base = Class.new { include Rack::Events::Abstract }
child = Class.new(base) { def on_start(req,res) = false }
raise unless base.new.on_start(nil,nil).nil? && child.new.on_start(nil,nil) == false
expected = ids.product([false,true]).map do |id,fail_call|
  if id.end_with?("#on_start")
    next [{"normal"=>{"v"=>"null"}},"null"]
  end
  q = Rack::MockRequest.allocate
  seen = []
  q.define_singleton_method(:request) do |verb,path,opts|
    raise ArgumentError unless path == "here" && opts == {}
    seen << verb
    raise "failure" if fail_call
    verb
  end
  answer = begin
    result = q.public_send(id.split("#").last,"here")
    {"normal"=>{"v"=>{"str"=>{"s"=>result}}}}
  rescue RuntimeError => e
    raise unless e.message == "failure"
    {"raised"=>{"e"=>{"str"=>{"s"=>e.message}}}}
  end
  raise unless seen.size == 1
  [answer,{"str"=>{"s"=>seen.first}}]
end
raise observed.zip(expected).reject { |a,b| a == b }.inspect unless observed == expected
puts "Seven wrappers in two worlds, one empty hook in both, plus override counterexample"
