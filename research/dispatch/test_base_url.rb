require "action_dispatch"
require "rack/mock"
require "json"

# Probe a single invocation; no claim about coverage of other entries.
def witness(klass, override: false)
  request = klass.new(Rack::MockRequest.env_for("/"))
  request.define_singleton_method(:host_with_port) { nil } if override
  names = %i[base_url host_with_port scheme server_authority]
  deps = names.to_h do |name|
    m = request.method(name)
    [name, [m.owner.name || "singleton", m.parameters, m.source_location]]
  end
  calls = []
  fiber = Fiber.current
  probe = TracePoint.new(:call) do |e|
    next unless Fiber.current.equal?(fiber) && e.self.equal?(request) && names.include?(e.callee_id)
    calls << [e.callee_id, e.defined_class.name || "singleton"]
  end
  begin
    result = probe.enable(target_thread: Thread.current) { request.base_url }
  rescue ArgumentError => error
    raise unless override && error.message.include?("given 1, expected 0")
    result = :arity_error
  end
  p [klass, calls, result]
  [deps, calls, result]
end

rack, rails, changed = [witness(Rack::Request), witness(ActionDispatch::Request),
                        witness(ActionDispatch::Request, override: true)]
raise unless rack.first[:base_url] == rails.first[:base_url]
raise unless rack.first[:host_with_port] != rails.first[:host_with_port]
raise unless rack.last == rails.last && rails.last.is_a?(String)
raise unless changed.last == :arity_error && changed[1].map(&:first).include?(:server_authority)
puts JSON.generate([rack, rails, changed])
