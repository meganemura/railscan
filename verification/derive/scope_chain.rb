# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "99c11c965367aca180ed9c75c989a01019c911ec357d30698735d75196b4a599"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "ebf0c9e4d98860f7db6963019d9f9ebb4ce5329f5f3e91ffec480fe75692695c"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
emit = lambda do |i,types,deps|
  next unless (deps & cut).empty?
  r = defs.fetch(i)
  owner,side,name = r[:key]
  raise unless r[:slots].size == types.size && r[:signature].all? { _1.first == "req" }
  decl = "class #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{types[0...-1].join(", ")}) -> (#{types.last})\nend\n"
  d = RBS::Parser.parse_signature(decl).last.first
  m = d.members.first
  f = m.overloads.first.method_type.type
  raise unless [d.name.to_s,m.kind.to_s,m.name.to_s] == r[:key] &&
    f.required_positionals.map { _1.type.to_s }+[f.return_type.to_s] == types
  r[:slots].zip(types).each do |s,t|
    raise if a[s[:index]].last
    a[s[:index]][1] = t
  end
  fragment << decl
end

# A location-scoped conditional contract, never inferred from a '?' suffix.
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
# Fixed-cluster front end. Explicitly expand the three source scopes and
# delegated relation calls. Every alternatives list must agree.
def tail(r) = r[:node].body.body.last
def op(k,n=0) = {name:k,argc:n,block:false}
def chain(n,root)
  return [] if n.slice == root
  raise n.slice unless Prism::CallNode === n && !n.safe_navigation? && n.receiver
  args = n.arguments&.arguments || []
  raise if args.any? { Prism::SplatNode === _1 }
  chain(n.receiver,root)+[{name:n.name.to_s,argc:args.length,block:!!n.block}]
end
read = ->(f) { File.read("#{root}/app/models/#{f}.rb") }
raise unless read.call("story").include?("story.topic_id ? where.not(topic_id: story.topic_id) : all") &&
  read.call("tag").include?("scope :active, -> { where(active: true) }") &&
  read.call("user").include?("has_many :votes,") && read.call("comment").include?("scope :from_thread_rcte")
raise unless defs[528][:body].start_with?("return Comment.none if") &&
  defs[886][:body].start_with?("return Story.none if") &&
  defs[899][:body].start_with?("return false if user.nil?\n\n    return user.is_moderator? if previewing")
plans = {}
add = lambda do |i,m,paths,deps=[],args=[]|
  plans[i] = {model:"::#{m}",paths:paths,conditions:deps+["dispatch"]+paths.flatten.map { _1[:name] }.uniq,args:args}
end
none = [op("none")]
add.call(528,"Comment",[none,chain(tail(defs[528]),"Comment")])
find = chain(tail(defs[885]),"Story")
add.call(885,"Story",[find],["url_input"],["::String?"])
rest = chain(tail(defs[886]),"Story.find_similar_by_url(url)")
pos = rest.index(op("outside_topic_of",1)) || raise
paths = [none]+[[op("where"),op("not",1)],[op("all")]].map { find+rest.take(pos)+_1+rest.drop(pos+1) }
add.call(886,"Story",paths,["outside_topic_of","url_reader"])
[888,890].each do |i|
  suffix = chain(tail(defs[i]),"similar_stories")
  add.call(i,"Story",paths.map { _1+suffix },plans[886][:conditions]+(i==888 ? ["viewer"] : []),i==888 ? ["::User?"] : [])
end
add.call(899,"Hat",[chain(tail(defs[899]),"Hat")],["preview_bool"])
add.call(1092,"Tag",[[op("where",1)]+chain(tail(defs[1092]),"Tag.active")],["active_scope"])
add.call(1110,"Vote",[chain(tail(defs[1110]),"votes")],["association"])
add.call(1017,"Topic",[chain(tail(defs[1017]),"Topic")],["route_string"],["::String"])
[659,1039].each do |i|
  add.call(i,"User",[chain(tail(defs[i]).value,"User")],["memo_closed"])
end
threads = defs[545][:node].body.body[-2].value
raise unless threads.name == :from_thread_rcte && defs[545][:body].include?("return Comment.none")
add.call(545,"Comment",[none,chain(threads.receiver,"Comment")+[op("from",1),op("order",1)]+
  chain(tail(defs[545]),"threads")],["thread_scope"])
Dir.mkdir(out)
rule = "#{__dir__}/ScopeChain.lean"
input = "#{out}/paths.json"
File.write(input,JSON.generate(plans.values.flat_map { |p| p[:paths].map { [p[:model],_1] } }))
log,ok = Open3.capture2("lean","--run",rule,input)
raise log unless ok.success?
results = JSON.parse(log.lines.last)
raise unless (cut-plans.values.flat_map { _1[:conditions] }).empty?
plans.each do |i,p|
  bounds = results.shift(p[:paths].size).uniq
  raise [i,bounds].inspect unless bounds.one? && bounds.first
  p[:body] = defs[i][:body]
  p[:type] = bounds.first
  p[:enabled] = (p[:conditions] & cut).empty?
  next unless p[:enabled]
  if i == 545
    raise if a[i].last
    a[i][1] = bounds.first # mixed Relation and Array callers, hold input
  else
    emit.call(i,p[:args]+bounds,[])
  end
end
raise unless results.empty?
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/scopes.json",JSON.pretty_generate({stats:stats,plans:plans,digest:digest,rule:Bridge133.sha(rule),log:log,cut:cut}))
p stats
