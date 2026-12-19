# frozen_string_literal: true
require_relative "reuse_sources"

def relation(kind,target)
  {kind:,target:,complete:true,dependencies:["conditional boot reflection, all association targets closed"]}
end
def prove(sources,models,links,action,hook)
  rows = NormalTailGraph.index(sources)
  summary = rows.values.filter_map { RecordReuse.summary(_1) }.first or return []
  result = rows.values.filter_map { |row| ReuseSources.from_local(row,summary,links,models) }
  entry = rows.values.find { _1[:key].last == action } or return result
  before = rows[[entry[:key].first,:instance,hook]] or return result
  owner = Prism.parse(sources.fetch(entry[:path])).value.statements.body.first
  return result unless owner.body.body.any? do |n|
    RecordReuse.plain?(n,:before_action) && !n.receiver && n.arguments&.arguments&.one? &&
      Prism::SymbolNode === n.arguments.arguments.first && n.arguments.arguments.first.unescaped == hook.to_s
  end
  flow = {entry:entry[:key],before:hook,digest:entry[:digest],mandatory:true,same_receiver:true,stable:true,
    dependencies:["before_action mandatory on this path, no skipped or bypassed entry, no writes up to argument read"]}
  %i[mandatory same_receiver stable].each do |k|
    raise if ReuseSources.callback(before,entry[:key],models,flow.merge(k=>false))
  end
  field = ReuseSources.callback(before,entry[:key],models,flow) or return result
  node = entry[:fn].body.body.find { |n| Prism::CallNode === n && Prism::BlockNode === n.block &&
    n.name == :transaction && Prism::ConstantReadNode === n.receiver && models.include?(n.receiver.name.to_s) }
  return result unless node
  caller = entry.merge(fn:node.block,context:{node:node.location.start_offset,requires:"ordinary transaction preserves self"})
  ReuseBinding.calls(caller).each do |call|
    wrapper = rows[[call.receiver.name.to_s,:singleton,call.name]] or next
    edge = {NormalTailGraph.site(caller,call)=>{wrapper:wrapper[:digest],complete:true,
      dependencies:["exact wrapper dispatch, loaded before filter and transaction"]}}
    raise if ReuseBinding.derive(caller,wrapper,call,summary,links,edge)
    proof = ReuseBinding.derive(caller,wrapper,call,summary,links,edge,field:)
    result << proof if proof
  end
  result
end

if ARGV.first
  root = File.join(ARGV.first,"app")
  sources = %w[models/mod_note controllers/mod/reparents_controller].to_h { |k| [k,File.read(File.join(root,"#{k}.rb"))] }
  models = %w[User Invitation ModNote]
  links = {["User",:invited_by_user]=>relation(:belongs_to,"User"),
    ["Invitation",:user]=>relation(:belongs_to,"User"),["User",:mod_notes]=>relation(:has_many,"ModNote")}
  solve = ->(src,edges) { prove(src,models,edges,:create,:load_user) }
  proofs = solve.call(sources,links)
  p proofs.map { |r| [r[:key].last,r[:types],r[:scope]] }
  raise unless proofs.size == 2
  raise unless links.keys.map { solve.call(sources,links.except(_1)).size } == [1,1,0]
  raise unless solve.call(sources.transform_values { _1.sub("before_action :load_user","before_action :load_user, if: :enabled") },links).size == 1
  raise unless solve.call(sources.transform_values { _1.sub("sender = invitation.user","sender = arbitrary") },links).size == 1
  raise unless solve.call(sources.transform_values { _1.sub("params.require(:id)","return if blocked") },links).size == 1
end
