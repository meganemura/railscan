require "prism"
require "digest"
require "json"

# Match the delivery transform and the observation that precedes yield.
# Ignore a method only if its entire callback shape is understood.
def stage(call)
  b = call.block
  return unless Prism::BlockNode === b && !call.receiver && !call.arguments &&
    b.parameters&.parameters&.requireds&.size == 2
  job,cont = b.parameters.parameters.requireds.map { _1.name.to_s }
  body = b.body.body
  if body.one? && body.first.slice.gsub(/\s+/," ") == "ActiveRecord::Base.uncached do #{cont}.call end"
    return {wrapper:"uncached"}
  end
  return unless body.size == 5 && body.last.slice == "#{cont}.call"
  read,assign,write,observe = body
  return unless Prism::LocalVariableWriteNode === read && read.value.slice == "#{job}.arguments[0]"
  return unless Prism::LocalVariableWriteNode === assign && Prism::IfNode === assign.value
  raw,item = read.name,assign.name
  cond = assign.value
  return unless cond.predicate.slice == "#{raw}.is_a?(Integer)" && cond.statements.body.one? &&
    cond.subsequent.is_a?(Prism::ElseNode) && cond.subsequent.statements.body.map(&:slice) == [raw.to_s]
  lookup = cond.statements.body.first
  return unless Prism::CallNode === lookup && Prism::ConstantReadNode === lookup.receiver &&
    lookup.slice == "#{lookup.receiver.slice}.find(#{raw})" && write.slice == "#{job}.arguments[0] = #{item}"
  return unless Prism::CallNode === observe && !observe.block && observe.arguments&.arguments&.one?
  kw = observe.arguments.arguments.first
  return unless Prism::KeywordHashNode === kw && kw.elements.one? && Prism::AssocNode === kw.elements.first
  guard = kw.elements.first.value
  return unless Prism::CallNode === guard && !guard.arguments && !guard.block && guard.slice == "#{item}.#{guard.name}"
  {model:lookup.receiver.slice,guard:guard.name,bytes:[read,lookup,write,guard,body.last].map { _1.location.start_offset }}
end

root,out = ARGV
index = {}
Dir.glob("#{root}/app/jobs/**/*.rb").each do |file|
  src = File.binread(file)
  tree = Prism.parse(src)
  raise unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |c|
    name = c.constant_path.slice
    raise if index.key?(name)
    calls = c.body.body.grep(Prism::CallNode).select { _1.name.to_s.end_with?("_perform") }
    stages = calls.map { |n| stage(n) if n.name == :around_perform }
    index[name] = {source:[file.delete_prefix(root+"/"),Digest::SHA256.hexdigest(src)],
      parent:c.superclass&.slice,stages:,defs:c.body.body.grep(Prism::DefNode).select { _1.name == :perform }.map { _1.name_loc.start_offset }}
  end
end
jobs = index.filter_map do |owner,row|
  next if row[:defs].empty?
  cursor = owner
  chain = []
  while cursor != "ActiveJob::Base" && index[cursor] && !chain.include?(cursor)
    chain << cursor
    cursor = index[cursor][:parent]
  end
  stages = chain.reverse.flat_map { index[_1][:stages] }
  result = {owner:,chain:,domain:"untyped",reached:nil}
  next result unless cursor == "ActiveJob::Base" && stages.none?(&:nil?) && stages.count { _1[:model] } == 1
  guard = stages.find { _1[:model] }
  model = guard[:model]
  result.merge(reached:{integer_hit:model,integer_miss:"raise",record:model,
    string:String.public_method_defined?(guard[:guard]) ? "String" : "raise under ordinary String lookup",
    other:"unchanged if observation succeeds",unknown_later_write:"untyped"})
end
p jobs.map { [_1[:owner],_1.dig(:reached,:string)] }
File.write(out,JSON.pretty_generate({index:,jobs:,accepted:false,
  premises:["standard single-key find, no overrides or missing-method fallback","observer does not mutate or rescue",
   "ordinary uncached yields once","no unindexed callback, prepend, wrapper, or later writes","delivery after deserialization only"]}))
