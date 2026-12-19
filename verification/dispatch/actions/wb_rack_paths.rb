require "action_dispatch"
require "action_dispatch/http/request"
require "json"
keys=%w[HTTP_AUTHORIZATION X-HTTP_AUTHORIZATION X_HTTP_AUTHORIZATION REDIRECT_X_HTTP_AUTHORIZATION]
hits=Hash.new(0)
[nil,"Bearer token","Other"].repeated_permutation(4) do |values|
  req=ActionDispatch::Request.new(keys.zip(values).to_h.compact)
  raise unless req.authorization==values.compact.first
  hits[req.authorization.to_s[/\ABearer (.+)\z/i,1]]+=1
end
%w[GET HEAD POST].each do |verb|
  req=ActionDispatch::Request.new("REQUEST_METHOD"=>verb)
  raise unless req.get? == (verb=="GET") && req.head? == (verb=="HEAD")
end
bad=Object.new
def bad.to_s = self
def bad.[](*) = :changed
req=ActionDispatch::Request.new(keys.last=>bad)
raise unless req.authorization.to_s[/\ABearer (.+)\z/i,1]==:changed
r=Rack::Request.new("REQUEST_METHOD"=>bad)
def bad.==(_) = :unexpected
raise unless r.get?.equal?(:unexpected)
p hits
