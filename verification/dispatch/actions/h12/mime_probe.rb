require "action_controller"
require "json"
require "digest"
klass=ActionController::MimeResponds::Collector
rows=%i[html json rss any].to_h do |selector|
  a,b=klass.new([]),klass.new([])
  one=a.public_send(selector)
  two=a.public_send(selector){:symbol}
  three=b.public_send(selector){:symbol}
  four=b.public_send(selector)
  raise unless one.equal?(two) && three.equal?(four)
  [selector,[a.method(selector).owner.name,one.class.name,three.class.name]]
end
m=ActionController::Base.instance_method(:respond_to)
puts JSON.pretty_generate({rails:ActionPack.version.to_s,owner:m.owner.name,source:Digest::SHA256.file(m.source_location.first).hexdigest,rows:})
