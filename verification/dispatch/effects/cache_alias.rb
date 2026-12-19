require_relative "cache_transfer"

# A tiny closed caller language. Each id designates a fresh stream;
# a saved Method closes over its receiver, not over the variable slot.
module CacheAlias
  module_function
  def analyze(src,body,iterator,collector,relation:nil)
    return unless [:same,:distinct].include?(relation)
    parsed = Prism.parse(src)
    return unless parsed.success?
    d = parsed.value.statements.body.first
    return unless parsed.value.statements.body.size == 1 && Prism::DefNode === d &&
      d.name == :run && d.parameters&.slice == "r, s" && !d.receiver && Prism::StatementsNode === d.body
    field = CachePath.route(iterator).first
    env = {r:[:response,0],s:[:response,relation == :same ? 0 : 1]}
    states = [[:nil],[:nil]]
    events = []
    statements = d.body.body
    statements[0...-1].each do |n|
      if Prism::LocalVariableWriteNode === n
        rhs = n.value
        if Prism::LocalVariableReadNode === rhs
          env[n.name] = env.fetch(rhs.name)
        elsif Prism::CallNode === rhs
          type,id = env.fetch(Collector.local(rhs.receiver))
          env[n.name] = case
          when type == :response && rhs.slice == "#{rhs.receiver.name}.stream" then [:stream,id]
          when type == :stream && rhs.slice == "#{rhs.receiver.name}.method(:write)" then [:writer,id]
          else return
          end
        else return
        end
        events << [:bind,n.location.start_offset,n.name,env[n.name]]
        next
      end
      if Prism::UnlessNode === n
        condition = n.predicate
        return unless Prism::CallNode === condition && condition.arguments && !n.else_clause &&
          n.statements && n.statements.body.size == 1
        lhs = Collector.local(condition.receiver)
        rhs = Collector.local(condition.arguments.arguments.first)
        return unless lhs && rhs && condition.slice == "#{lhs}.equal?(#{rhs})" &&
          [lhs,rhs].all? { |key| env.fetch(key).first == :stream }
        same = env[lhs] == env[rhs]
        events << [:equal,n.location.start_offset,lhs,rhs,same]
        next if same
        n = n.statements.body.first
      end
      return unless Prism::CallNode === n
      type,id = env.fetch(Collector.local(n.receiver))
      if type == :stream && n.slice == "#{n.receiver.name}.body"
        states[id] = CacheTransfer.transfer(body,field,states[id],normal:true,same_receiver:true,activation_closed:true)
      elsif (type == :writer && n.slice == "#{n.receiver.name}.call(\"z\")") ||
            (type == :stream && n.slice == "#{n.receiver.name}.write(\"z\")")
        states[id] = [:unknown] # no reliance on commit hooks preserving nil
      else
        return
      end
      events << [n.name,n.location.start_offset,id,states[id]]
    end
    last = statements.last
    return unless Prism::CallNode === last
    type,id = env.fetch(Collector.local(last.receiver))
    return unless type == :response && last.slice == "#{last.receiver.name}.body_parts"
    CachePath.check(collector,iterator,states:states[id],roots:{stream:id,relation:,events:},sealed:true)
      .merge(source:Digest::SHA256.hexdigest(src),body:Digest::SHA256.hexdigest(body))
  rescue KeyError
    nil
  end

  # For exactly two inputs there are two partitions. Only when the
  # standard identity predicate and both sealed call paths are established.
  def both(src,body,iterator,collector,standard_identity:false)
    return unless standard_identity
    paths = [:same,:distinct].map { |rel| analyze(src,body,iterator,collector,relation:rel) }
    return if paths.any?(&:nil?)
    {keep:paths.all? { _1[:keep] },paths:}
  end
end

return unless $PROGRAM_NAME == __FILE__
owner = ActionDispatch::Response::Buffer
body = CacheTransfer.source(owner.instance_method(:body))
iterator = CacheTransfer.source(owner.instance_method(:each))
collector = CacheTransfer.source(ActionDispatch::Response.instance_method(:body_parts))
# Inputs are distinct, pristine Response/Buffer pairs. The supplied
# singleton iterators do not mutate other streams. No commit callbacks.
counts = Hash.new(0)
%w[a b].product(%w[a b],%w[direct saved],%w[r s]).each do |before,after,route,read|
  action = route == "direct" ? 'x.write("z")' : 'm.call("z")'
  src = "def run(r, s); a = r.stream; b = s.stream; a.body; b.body; x = #{before}; m = x.method(:write); x = #{after}; #{action}; #{read}.body_parts; end"
  raise if CacheAlias.analyze(src,body,iterator,collector)
  proof = CacheAlias.analyze(src,body,iterator,collector,relation: :distinct)
  raise unless proof
  bad = src.sub(action,"unknown(x)")
  raise if CacheAlias.analyze(bad,body,iterator,collector,relation: :distinct)
  responses = Array.new(2) do
    input = ["ok"]
    def input.each
      yield("ok") << 65
    end
    ActionDispatch::Response.new(200,{},input)
  end
  out = Class.new { class_eval(src) }.new.run(*responses)
  raise unless out == (proof[:keep] ? ["okA"] : ["ok",65])
  shared = CacheAlias.analyze(src,body,iterator,collector,relation: :same)
  raise if shared[:keep]
  input = ["ok"]
  def input.each
    yield("ok") << 65
  end
  single = ActionDispatch::Response.new(200,{},input)
  raise unless Class.new { class_eval(src) }.new.run(single,single) == ["ok",65]
  counts[proof[:keep]] += 1
  puts JSON.generate(proof)
end
warn counts.inspect
