require_relative "witness"
require "open3"
gem "rack","3.2.9"
require "rack/request"

file, line = Rack::Request::Helpers.instance_method(:base_url).source_location
bytes = File.binread(file)
defs = []
tree = Prism.parse(bytes)
raise unless tree.success?
Inventory.walk(tree.value) { |d,*| defs << d if d.name == :base_url && d.location.start_line == line }
raise unless defs.one?
row = Witness.pair(defs.first,Digest::SHA256.hexdigest(bytes))
out,status = Open3.capture2("lean","--run","UrlFixture.lean",stdin_data: JSON.generate(row)+"\n")
abort out unless status.success?
actual = out.lines.map { |l| JSON.parse(l) }
bad, log = actual.delete_at(2)
raise unless bad == "unknown" && log == %w[first scheme nonstring]
value = Object.new
value.define_singleton_method(:to_s) { 3 }
probe = Rack::Request.new({})
probe.define_singleton_method(:host_with_port) { value }
probe.define_singleton_method(:scheme) { "http" }
raise unless probe.base_url.start_with?("http://#<Object:")
puts "Non-string to_s: MRI fallback, model unknown"
direct, arity = actual.pop(2)
expected = %w[direct default empty fallback raise].map do |mode|
  env = {"rack.url_scheme"=>"http"}
  env["HTTP_HOST"] = "example.org:81" if mode == "direct"
  env["HTTP_HOST"] = "example.org:80" if mode == "default"
  req = Rack::Request.new(env)
  events = []
  if %w[fallback raise].include?(mode)
    req.define_singleton_method(:host_with_port) do |*args|
      events << (args.empty? ? "first" : "second")
      args.first
    end
    req.define_singleton_method(:server_authority) do
      events << (mode == "raise" ? "raise" : "server")
      raise "stop" if mode == "raise"
      "local"
    end
    req.define_singleton_method(:scheme) { events << "scheme"; "http" }
  end
  result = begin
    {"normal"=>{"v"=>{"str"=>{"s"=>req.base_url}}}}
  rescue RuntimeError => e
    raise unless e.message == "stop"
    {"raised"=>{"e"=>{"str"=>{"s"=>"RuntimeError"}}}}
  end
  [result,events]
end
raise unless actual.length == expected.length
expected.zip(actual).each do |(result,events),(outcome,log)|
  raise [result,outcome,events,log].inspect unless result == outcome && (events.empty? || events == log)
end
puts "URL: 3 unmodified results, 2 controlled exits with ordered sends"

gem "actionpack", "8.1.4.1"
require "action_dispatch"
def dispatch_key(req)
  [:base_url,:host_with_port,:server_authority,:scheme].map do |selector|
    m = req.method(selector)
    [selector,m.owner,m.parameters,m.source_location]
  end
end
env = {"HTTP_HOST"=>"example.org:81","rack.url_scheme"=>"http"}
plain = Rack::Request.new(env.dup)
wrapped = ActionDispatch::Request.new(env.dup)
a,b = [plain,wrapped].map { |r| dispatch_key(r) }
raise unless a.first == b.first && a[1][1] != b[1][1] && a[1][2].map(&:first) == [:opt] && b[1][2].empty?
raise unless wrapped.base_url == plain.base_url
raise unless direct.first == {"normal"=>{"v"=>{"str"=>{"s"=>wrapped.base_url}}}}
events = []
wrapped.define_singleton_method(:host_with_port) { events << "first"; nil }
wrapped.define_singleton_method(:server_authority) { events << "server"; "local" }
raise if dispatch_key(wrapped) == b
begin
  wrapped.base_url
  raise "expected arity mismatch"
rescue ArgumentError => e
  raise unless e.message.include?("given 1, expected 0")
  raise unless arity == [{"raised"=>{"e"=>{"str"=>{"s"=>"ArgumentError"}}}},events]
end
puts "Distinct internal owners, equal direct values, fallback arity exception"
