# frozen_string_literal: true
require_relative "controller_origins"
require_relative "persistence_origins"
require_relative "memo_tail_dispatch"

# Source-only upper candidates, conditional on complete dispatch. Keep
# the raw definition count even when no unambiguous key can be indexed.
module TailComposition
  module_function
  def inputs(files)
    defs = []
    models = []
    files.each do |path,source|
      nodes = [Prism.parse(source).value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.grep(Prism::DefNode).each { |n| defs << [path,n.location.start_offset] }
      nodes.grep(Prism::ClassNode).each do |n|
        models << n.constant_path.slice if n.superclass&.slice == "ApplicationRecord"
      end
    end
    [defs,models.uniq]
  end

  def controller(row,api,incidental:false)
    return unless row[:path].include?("/app/controllers/") && row[:key][1] == :instance
    nodes = [row[:fn]]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    sites = nodes.grep(Prism::CallNode).filter_map do |call|
      rule = api[call.name] or next
      [NormalTailGraph.site(row,call),rule.merge(complete:true,dependencies:[
        "controller ancestry and exact framework dispatch assumed",*rule[:assumed]])]
    end.to_h
    ControllerOrigins.derive(row,sites,nonlocal:true,incidental:)
  end

  def persistence(row,api,models)
    item = PersistenceOrigins.candidate(row,api,models) or return
    edge = {item:,complete:true,dependencies:["conventional models and persistence dispatch",*item[:contract][:assumed]]}
    PersistenceOrigins.solve(row,api,models,{item[:site]=>edge},blocks:true)
  end

  def solve(rows,models,contracts,omit:[],incidental:false)
    controller = ControllerOrigins.contracts(contracts).except(*omit)
    persistence = PersistenceOrigins.contracts(contracts).except(*omit)
    memo,links = MemoTailDispatch.build(rows,models:,closed:rows.keys.map(&:first).uniq,boot:"source hypothesis")
    base = TailOrigins.seeds(rows,memo)
    evidence = {}
    rows.each do |key,row|
      fact = controller(row,controller,incidental:) || persistence(row,persistence,models)
      evidence[key] = fact if fact
    end
    common = base.keys & evidence.keys
    raise common.inspect unless common.all? { |key| base[key][:types] == evidence[key][:types] }
    initial = NormalTailGraph.solve(rows,links,seeds:base)
    combined = NormalTailGraph.solve(rows,links,seeds:base.merge(evidence))
    raise unless initial.all? { |key,p| combined.fetch(key)[:types] == p[:types] }
    [initial,evidence,combined]
  end

  def inventory(root,contracts)
    files = Dir[File.join(root,"app/**/*.rb")].sort.to_h { |path| [path,File.read(path)] }
    defs,models = inputs(files)
    rows = NormalTailGraph.index(files)
    initial,api,combined = solve(rows,models,contracts)
    typed = combined.to_h do |key,proof|
      row = rows.fetch(key)
      [[row[:path],row[:fn].location.start_offset],proof]
    end
    raise unless typed.size == combined.size && (typed.keys-defs).empty?
    full = defs.map { |id| [id,typed[id]] }
    stats = {total:defs.size,indexed:rows.size,base:initial.size,api:api.size,combined:combined.size,
      unproven:defs.size-combined.size,overlap:(initial.keys & api.keys).size,
      transitive: (combined.keys-initial.keys-api.keys).size}
    [stats,full,rows,models]
  end
end

if $PROGRAM_NAME == __FILE__
  stats,records,rows,models = TailComposition.inventory(*ARGV)
  puts JSON.generate(stats)
  records.each { |entry| puts JSON.generate(entry) }
end
