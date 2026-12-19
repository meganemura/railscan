# frozen_string_literal: true
require_relative "inventory"
require_relative "request_vote"
require "open3"

root,request,out = ARGV
Dir.mkdir(out)
prior = JSON.parse(File.read("#{request}/plans.json"))
all = Inventory.sources(root)
raise unless prior.fetch("inventory").to_json == all.map { _1.slice(:key,:path,:site,:sha,:params) }.to_json
models = {}
Dir.glob("#{root}/app/models/**/*.rb").each do |file|
  src = File.read(file)
  ast = Prism.parse(src)
  raise file unless ast.success?
  ast.value.statements.body.grep(Prism::ClassNode).each do |cls|
    next unless cls.superclass
    name = cls.constant_path.slice
    (models[name] ||= []) << [cls.superclass.slice,file.delete_prefix("#{root}/"),Digest::SHA256.hexdigest(src)]
  end
end
raise unless models.fetch("ApplicationRecord").one? && models["ApplicationRecord"].first.first == "ActiveRecord::Base"
ops = %w[find_by find_by! find_or_initialize_by guarded_first find admin_stable array_writer_absent]
# Pinned lowering witnesses for the two ④ traces. Any body edit requires re-extraction.
votes = {
  ["::CommentsController",:instance,:find_comment] =>
    ["b19bbb3c434d0dc1afd136edbf414e4f9721a6cfe9559cdbf3f85e3c42af4d5a","class","private "],
  ["::StoryFinder",:instance,:find_story] =>
    ["8c2f397f8c5b253c4958189fcfb5cab283c83c3387e19d684124a1f489c2e4e5","module",""]
}
counts = all.map { _1[:key] }.tally
plans = all.filter_map do |r|
  next unless r[:path].start_with?("app/controllers/") && r[:params].empty? &&
    r[:key][1] == :instance && counts[r[:key]] == 1
  body = r[:node].body
  next unless Prism::StatementsNode === body
  if (vote = votes[r[:key]])
    digest,kind,visibility = vote
    next unless Digest::SHA256.hexdigest(r[:node].slice) == digest
    first,fallback,branch,result = body.body
    name = VoteShape.lower(body) or raise "pinned trace mismatch"
    next unless models[name]&.one? && models[name].first.first == "ApplicationRecord"
    next r.slice(:key,:site,:path,:sha).merge(model:"::#{name}",op:"admin_vote",
      model_source:models[name].first,root_source:models["ApplicationRecord"].first,
      kind:kind,visibility:visibility,digest:digest,guard:[fallback.predicate.slice,branch.predicate.slice],
      setter:branch.statements.body.first.name,result:result.slice,
      requires:%w[find_by find admin_stable array_writer_absent])
  end
  guard = body.body[0...-1].map(&:slice)
  next unless guard.empty? || guard == ["params.require(:id)"]
  expr = body.body.last
  expr = expr.value if Prism::InstanceVariableWriteNode === expr
  guarded = Prism::IfNode === expr
  if guarded
    next unless !expr.subsequent && expr.statements&.body&.one? &&
      expr.predicate.slice.match?(/\A(?:params|session)\[:\w+\]\.present\?\z/)
    tail = expr.statements.body.first
    next unless Prism::CallNode === tail && tail.name == :first && !tail.arguments &&
      !tail.block && !tail.safe_navigation?
    guard = [expr.predicate.slice]
    expr = tail.receiver
  end
  next unless Prism::CallNode === expr && !expr.block && !expr.safe_navigation?
  next unless guarded ? expr.name == :where : ops.first(3).include?(expr.name.to_s)
  op = guarded ? "guarded_first" : expr.name.to_s
  recv = expr.receiver
  if Prism::CallNode === recv && recv.name == :preload && !recv.block && !recv.safe_navigation? &&
      recv.arguments&.slice&.match?(/\A\w+: :\w+\z/)
    recv = recv.receiver
  end
  next unless Prism::ConstantReadNode === recv
  name = recv.slice
  next unless models[name]&.one? && models[name].first.first == "ApplicationRecord"
  next unless expr.arguments&.slice&.match?(/\A\w+: (?:params|session)(?:\[:\w+\]|\.expect\(:\w+\))\z/)
  lines = File.readlines("#{root}/#{r[:path]}").take(r[:site].first-1)
  next unless lines.grep(/^  (private|public|protected)\s*$/).last&.strip == "private"
  r.slice(:key,:site,:path,:sha).merge(model:"::#{name}",op:op,model_source:models[name].first,
    root_source:models["ApplicationRecord"].first,guard:guard,site_text:expr.slice)
end
raise if plans.empty?
cases = [ops,*ops.map { ops-[_1] }]
file = "#{out}/lookup.json"
File.write(file,JSON.generate(cases.flat_map { |available| plans.map { _1.merge(available:available) } }))
log,ok = Open3.capture2("lean","--run","#{__dir__}/Lookup.lean",file)
raise log unless ok.success?
answers = JSON.parse(log.lines.last)
raise unless answers.size == plans.size*cases.size
base = File.read("#{request}/local.rbs")
n = prior.fetch("summary").fetch("stages").fetch("local")
answers.each_slice(plans.size).with_index do |types,i|
  text = base + plans.zip(types).filter_map do |p,t|
    raise unless !!t == (p.fetch(:requires,[p[:op]]) - cases[i]).empty?
    next unless t
    "#{p.fetch(:kind,"class")} #{p[:key].first}\n  #{p.fetch(:visibility,"private ")}def #{p[:key].last}: () -> #{t}\nend\n"
  end.join
  decls = RBS::Parser.parse_signature(text).last
  keys = decls.map { [_1.name.to_s,_1.members.first.name] }
  raise unless keys.uniq.size == keys.size && keys.size == n+types.compact.size
  File.write("#{out}/arm#{i}.rbs",text)
  p [ops-cases[i],keys.size]
end
