require "action_dispatch"
require "action_dispatch/middleware/flash"
flash = ActionDispatch::Flash::FlashHash.new
proxy = flash.now
raise unless proxy.equal?(flash.now)
value = Object.new
raise unless proxy.public_send(:[]=, :k, value).equal?(value)
raise unless flash[:k].equal?(value)
flash.sweep
raise if flash.key?(:k)
proxy[:k] = value
flash.keep(:k)
flash.sweep
raise unless flash[:k].equal?(value)
def proxy.[]=(k, v)
  nil
end
raise unless (proxy[:k] = 1) == 1 && proxy.public_send(:[]=, :k, 1).nil?
