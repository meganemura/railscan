require "prism"
require "digest"
require "json"
require_relative "../../../tmp/two/result_graph"

# Restricted source summaries. Match whole methods and whole caller grammar.
# These are obligations for a separate world/dispatch verifier, not defaults.
module Late
  module_function
  REQUIRED = %i[entries exact_receiver stable_lookup standard_array fresh_frame
                pure_construction no_interference].freeze
  FORWARD = :public_try_bang_nonretaining
  MUTATE = "return unless result.is_a?(Array); result = result.first if result.first.is_a?(Array); result << self << self"
  # Summary tuples: store the block, invoke now, mutate the returned object
  # now or at fire, re-invoke, or reflect into the frame.
  HOSTS = {
    discard: ["yield :ok; nil","nil"],
    immediate: ["result = yield :ok; #{MUTATE}","nil"],
    delayed: ["@result = yield :ok; nil","result = @result; #{MUTATE}"],
    replay: ["@saved = block; nil","result = @saved.call(:ok); #{MUTATE}"],
    binding: ["@saved = block; nil","@saved.binding.local_variable_get(:a) << self"],
    both: ["@saved = block; result = block.call(:ok); #{MUTATE}","@saved.binding.local_variable_get(:a) << self"]
  }.freeze

  def host(kind)
    first,last = HOSTS.fetch(kind)
    arg = first.include?("@saved") ? "(&block)" : ""
    "class Feed; def each#{arg}; #{first}; end; def fire; #{last}; end; end"
  end

  def classify(body)
    case body
    when "a","a << Ticket.new","next a" then [:a,0]
    when "b","b.push(Ticket.new)","other ? b : nil" then [:b,0]
    when "[a]" then [:a,1]
    when "a.dup","next a.dup","[a.dup]" then [:copy,body.start_with?("[") ? 1 : 0]
    when "a << Ticket.new; nil","nil" then [:none,0]
    end
  end

  def source_info(src)
    parse = Prism.parse(src)
    return unless parse.success?
    nodes = parse.value.statements.body
    return unless nodes.size == 1 && Prism::DefNode === nodes.first &&
      Prism::StatementsNode === nodes.first.body
    each = nodes.first.body.body.find { |n| Prism::CallNode === n && n.block }
    return unless each && Prism::BlockNode === each.block && each.block.body
    body = each.block.body.slice
    origin = classify(body)
    return unless origin
    pattern = /\Adef run\(other\); a=\[Ticket.new\]; b=a; other\.(each|try!\(:each\)) \{ \|x\| #{Regexp.escape(body)} \}; (a=\[Ticket.new\];)? (a.pop; a << Ticket.new;)? other.fire; a.each \{ \|x\| consume\(x\) \}; end\z/
    m = pattern.match(src)
    return unless m
    {origin:,append:(body.start_with?("a << ") ? :a : body.start_with?("b.push") ? :b : nil),rebind:!!m[2],pop:!!m[3],forward:m[1] != "each",
     registration:each.location.start_offset,producer:each.block.body.location.start_offset,
     delivery:nodes.first.body.body[-2].location.start_offset,read:nodes.first.body.body.last.location.start_offset}
  end

  def check(src,receiver,facts:[])
    evidence = {sha:[src,receiver].map { Digest::SHA256.hexdigest(_1) }}
    info = source_info(src)
    return evidence.merge(keep:false,gaps:[:caller]) unless info
    kind = HOSTS.keys.find { |k| host(k) == receiver }
    required = REQUIRED + (info[:forward] ? [FORWARD] : [])
    gaps = required - facts
    gaps << :unknown_recipient unless kind
    gaps << :frame_access if [:binding,:both].include?(kind)
    read = info[:rebind] ? 1 : 0
    name,depth = info[:origin]
    # Delaying the mutation of a returned reference differs from delaying
    # the evaluation of the captured local cell that produces it.
    target = case name
    when :a then kind == :replay ? read : 0
    when :b then 0
    when :copy then 2
    end
    writes = []
    if [:immediate,:delayed,:replay,:both].include?(kind) && target
      stage = [:immediate,:both].include?(kind) ? :registration : :delivery
      # Two writes survive even one intervening pop on this identity.
      writes << [stage,target,depth,2]
      gaps << :foreign if target == read
    end
    eq = Inference::Equation.new(["::Ticket"],[],gaps)
    answer = Inference::ResultGraph.new(sink:eq).solve.fetch(:sink)
    evidence.merge(info:,kind:,required:,read:,writes:,gaps:,equation:eq.to_h,keep:answer.settled?)
  end
end
