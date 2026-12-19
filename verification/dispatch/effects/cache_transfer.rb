require_relative "cache_path"

# Partial correctness on the immediate normal edge. An iterator may
# reenter and edit the field during construction, but the final assignment
# dominates that edit. This requires an intact local binding and ordinary
# string creation, not a pure iterator. Abrupt edges have no such guarantee.
module CacheTransfer
  module_function
  def transfer(src,field,input,normal:,same_receiver:,activation_closed:)
    return [:unknown] unless normal && same_receiver && activation_closed && !input.empty?
    d = CachePath.parse_one(src)
    return [:unknown] unless Prism::DefNode === d && !d.receiver && !d.parameters &&
      Prism::StatementsNode === d.body && d.body.body.size == 1
    op = d.body.body.first
    return [:unknown] unless Prism::InstanceVariableOrWriteNode === op && op.name == field &&
      Prism::BeginNode === op.value && !op.value.rescue_clause && !op.value.ensure_clause &&
      !op.value.else_clause && op.value.statements
    parts = op.value.statements.body
    return [:unknown] unless parts.size == 3 && Prism::LocalVariableWriteNode === parts.first
    local = parts.first.name
    return [:unknown] unless parts.first.value.slice == '+""' && Collector.local(parts.last) == local
    loop_node = parts[1]
    return [:unknown] unless Prism::CallNode === loop_node && Prism::BlockNode === loop_node.block
    params = loop_node.block.parameters
    return [:unknown] unless Prism::BlockParametersNode === params && params.parameters
    x = params.parameters.requireds.first
    return [:unknown] unless Prism::RequiredParameterNode === x && local != x.name &&
      loop_node.slice == "each { |#{x.name}| #{local} << #{x.name} }"
    input.map { |v| [:nil,:exact_string].include?(v) ? :exact_string : :unknown }.uniq
  end

  def source(m)
    file,line = m.source_location
    nodes = [Prism.parse_file(file).value]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    matches = nodes.grep(Prism::DefNode).select { |d| d.location.start_line == line && d.name == m.name }
    raise unless matches.one?
    matches.first.slice
  end
end

if $PROGRAM_NAME == __FILE__
  owner = ActionDispatch::Response::Buffer
  body = CacheTransfer.source(owner.instance_method(:body))
  iterator = CacheTransfer.source(owner.instance_method(:each))
  collector = CacheTransfer.source(ActionDispatch::Response.instance_method(:body_parts))
  key = CachePath.route(iterator).first
  accepted = 0
  [[:nil],[:exact_string],[:nil,:exact_string],[:unknown],[]].product([true,false],[true,false],[true,false]).each do |inputs,normal,same,closed|
    states = CacheTransfer.transfer(body,key,inputs,normal:,same_receiver:same,activation_closed:closed)
    decision = CachePath.check(collector,iterator,states:,roots:{stream:1,generation:2,receiver:0},sealed:closed)
    ok = normal && same && closed && !inputs.empty? && !inputs.include?(:unknown)
    raise unless ok == decision[:keep]
    accepted += 1 if ok
    puts JSON.generate(decision.merge(body:Digest::SHA256.hexdigest(body),inputs:,normal:,same:,closed:))
  end
  raise unless accepted == 3

  # The same reentry can be overwritten on success and survive on rescue.
  [true,false].each do |normal|
    a = []
    r = ActionDispatch::Response.new(200,{},a)
    buffer = r.stream
    a.define_singleton_method(:each) do |&emit|
      buffer.instance_variable_set(key,65)
      raise "abrupt" unless normal
      emit.call("ok")
    end
    begin
      buffer.body
      raise unless normal
    rescue RuntimeError => e
      raise unless !normal && e.message == "abrupt"
    end
    raise unless r.body_parts == (normal ? ["ok"] : [65])
  end
end
