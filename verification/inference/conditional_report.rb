# frozen_string_literal: true
require_relative "format_join"
require_relative "guarded_fallback"

module ConditionalReport
  module_function
  def add!(known,extra)
    extra.each do |key,proof|
      raise key.inspect if known[key] && known[key][:types].sort != proof[:types].sort
      known[key] ||= proof
    end
  end

  def solve(root,contracts,schema_path,log)
    templates = File.readlines(log).grep(/^\{/).to_h do |line|
      proof = JSON.parse(line,symbolize_names:true)
      [proof.fetch(:method).to_sym,proof]
    end
    stats,records,rows,models = TailComposition.inventory(root,contracts)
    schema = SchemaPairs.schema(File.read(schema_path))
    bindings = models.to_h { |m| [m,m.gsub(/([a-z])([A-Z])/,'\1_\2').downcase.sub(/y$/,"ie")+"s"] }
    _,_,known = IndependentSignatures.solve(rows,models,contracts)
    add!(known,SchemaPairs.solve(rows,bindings,schema).last)
    add!(known,YieldedContract.solve(rows,{write:YieldedContract.cache_contract}))
    ENV["COUNT_BRANCHES"] = "1"
    scopes = CountScopeGraph.index(root)
    spawned,_ = SpawnFixedPoint.solve(rows,models,templates,scopes)
    add!(known,spawned)
    baseline = known.dup
    add!(known,FormatJoin.solve(rows,ControllerOrigins.contracts(contracts)))
    rows.each do |key,row|
      proof = RescuedBody.assignment(row,spawned) || RescuedBody.derive(row)
      add!(known,{key=>proof}) if proof
      site = GuardedFallback.shape(row[:fn]) or next
      next unless models.include?(site[:model].to_s)
      origin = GuardedFallback.solve(row[:fn],site:,finders:true,stable_receiver:true,truthy_gate:true,
        missing_on_array:true,dependencies:["standard AR lookup including array ids","stable gate and missing Array setter"])
      add!(known,{key=>row.except(:fn).merge(origin:,types:origin[:inputs]-origin[:excluded],verified:false)})
    end
    [stats,records,rows,baseline,known]
  end

  def blockers(entries,rows)
    entries.filter_map do |_,key,types,_|
      next if types
      next :unindexed unless key
      body = rows.fetch(key)[:fn].body
      tail = Prism::StatementsNode === body ? body.body.last : body
      Prism::CallNode === tail ? [:call,tail.name] : tail&.type || :empty
    end.tally.sort_by { |_,n| -n }
  end
end

if $PROGRAM_NAME == __FILE__
  stats,records,rows,base,known = ConditionalReport.solve(*ARGV)
  counts,entries = SourceSignatures.report(records,rows,known)
  gaps = ConditionalReport.blockers(entries,rows)
  raise unless known.values.all? { _1[:verified] == false } &&
    counts[:unknown] == gaps.sum(&:last) && counts.values.sum == stats[:total]
  warn [stats[:total],base.size,known.size,counts].inspect
  warn gaps.take(12).inspect
  entries.each { |entry| puts JSON.generate([*entry,known[entry[1]]]) }
end
