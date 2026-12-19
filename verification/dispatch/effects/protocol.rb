require_relative "callback"

# Source gate for a synchronous poll adapter. The carrier is fresh, private
# to the invocation, and discarded at exit. Registration is unique and
# closed, Integer#times is standard, and count is a nonnegative integer.
# These premises come from the harness, not from a method name.
module Protocol
  module_function

  def check(adapter,inventory:)
    return :inventory unless inventory == :sealed_fresh
    parsed = Prism.parse(adapter)
    return :parse unless parsed.success?
    defs = parsed.value.statements.body
    return :entry unless defs.size == 2 && defs.all? { Prism::DefNode === _1 && !_1.receiver }
    reg, poll = defs
    return :registration unless reg.slice == "def register(cb); @saved = cb; nil; end"
    return :delivery unless poll.name == :poll && !poll.parameters && Prism::StatementsNode === poll.body
    send_node, last = poll.body.body
    return :delivery unless Prism::CallNode === send_node && send_node.name == :times &&
      send_node.receiver&.slice == "@count" && Prism::BlockNode === send_node.block
    body = send_node.block.body
    return :result_escape unless Prism::StatementsNode === body && body.body.size == 1 &&
      body.body.first.slice == "@saved.call(:outside)" && Prism::NilNode === last
    canonical = "#{reg.slice}\ndef poll; @count.times { @saved.call(:outside) }; nil; end"
    :extra_effect unless adapter == canonical
  end

  def analyze(src,adapter,inventory:nil)
    digest = Digest::SHA256.hexdigest(adapter)
    gap = check(adapter,inventory:)
    result = gap ? {keep:false,gaps:[gap]} : Callback.analyze(src,closed:true)
    result.merge(adapter:digest,inventory:,source:Digest::SHA256.hexdigest(src))
  end
end

if $PROGRAM_NAME == __FILE__
  source = Callback.render(1,:a,:a,:a,:b,:a,2,true,[:bound,:b])
  adapter = "def register(cb); @saved = cb; nil; end\ndef poll; @count.times { @saved.call(:outside) }; nil; end"
  raise unless Protocol.analyze(source,adapter,inventory: :sealed_fresh)[:keep]
  raise if Protocol.analyze(source,adapter)[:keep]
  mutations = [
    adapter.sub("@saved.call","@stolen = @saved.call"),
    adapter.sub("@saved.call","yield @saved.call"),
    adapter.sub("@saved.call","@saved.call(:outside).clear; @saved.call"),
    adapter.sub("@count.times","@count&.times"),
    adapter.sub("nil; end","export(cb); nil; end"),
    adapter + "\ndef again; @saved.call(:outside); end",
    adapter.sub("}; nil","}; @saved"),
    adapter.sub("@count.times","@count.times(unsafe)")
  ]
  mutations.each do |bad|
    result = Protocol.analyze(source,bad,inventory: :sealed_fresh)
    raise if result[:keep]
    puts JSON.generate(result)
  end
  # A saved Method can expose an otherwise disjoint array via the result.
  pair = [adapter,mutations.first].map do |text|
    carrier = Class.new { class_eval(text) }.new
    carrier.instance_variable_set(:@count,2)
    a = []
    carrier.register(a.method(:<<))
    carrier.poll
    leak = carrier.instance_variable_get(:@stolen)
    leak&.clear
    a.size
  end
  raise unless pair == [2,0]
  warn "carrier 1 retained / 8 rejected; return alias #{pair.inspect}"
end
