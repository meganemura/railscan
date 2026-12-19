require_relative "cache_alias"

body = CacheTransfer.source(ActionDispatch::Response::Buffer.instance_method(:body))
iterator = CacheTransfer.source(ActionDispatch::Response::Buffer.instance_method(:each))
collector = CacheTransfer.source(ActionDispatch::Response.instance_method(:body_parts))

def response
  input = ["ok"]
  def input.each
    yield("ok") << 65
  end
  ActionDispatch::Response.new(200,{},input)
end

counts = Hash.new(0)
["", " unless a.equal?(b)"].product(%w[a b],%w[a b],%w[direct saved],%w[r s]).each do |guard,first,last,route,read|
  action = route == "direct" ? 'x.write("z")' : 'm.call("z")'
  src = "def run(r, s); a = r.stream; b = s.stream; a.body; b.body; x = #{first}; m = x.method(:write); x = #{last}; #{action}#{guard}; #{read}.body_parts; end"
  raise if CacheAlias.both(src,body,iterator,collector)
  proof = CacheAlias.both(src,body,iterator,collector,standard_identity:true)
  runner = Class.new { class_eval(src) }.new
  shared = response
  results = [runner.run(shared,shared),runner.run(response,response)]
  raise unless proof[:paths].map { _1[:keep] } == results.map { _1 == ["okA"] }
  raise unless proof[:keep] == results.all? { _1 == ["okA"] }
  counts[[guard.empty?,proof[:keep]]] += 1
  if proof[:keep]
    # Ruby allows replacement of equal? on an individual stream.
    single = response
    def (single.stream).equal?(_); false; end
    raise unless runner.run(single,single) == ["ok",65]
  end
  puts JSON.generate(proof)
end
warn counts.inspect
