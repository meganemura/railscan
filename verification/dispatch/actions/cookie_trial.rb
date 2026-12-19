require "action_controller"
require "action_dispatch/middleware/cookies"
require_relative "cookie_exit"
def trial(block)
  jar_loop(Prism.parse("def action; cookies.each { |key,v| #{block} }; end").value.statements.body.first)
end
raise unless trial("next if key.empty?; cookies.delete(key)")
["break 1","return","cookies[:x] = 1","other(cookies)"].each { raise if trial(_1) }
q=ActionDispatch::Request.new(Rack::MockRequest.env_for("/", "HTTP_COOKIE"=>"bare; normal=abc; =v"))
jar=q.cookie_jar
result=jar.each { |key,v| jar.delete(key) if key.empty? }
raise unless result=={"bare"=>nil,"normal"=>"abc"}
jar[:n]=7
raise unless result["n"]==7
p [Rack.release,ActionPack.version.to_s,result]
