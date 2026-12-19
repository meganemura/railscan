# At each site retain path-local facts even when the union cannot close.
require "json"
require "digest"
module PathUnion
  def self.derive(entries, alternatives, coverage:, lost: [])
    raise unless entries.any? && entries.uniq==entries && (alternatives.keys-entries).empty?
    active={}
    pending={}
    entries.each do |key|
      fact=alternatives[key]
      unless fact
        pending[key]=["absent branch"]
        next
      end
      deps=fact.fetch("requires")
      raise unless deps.any? && fact.fetch("owners").any? && !fact.fetch("result").empty?
      reasons=deps & lost
      reasons<< "nonvalue" if fact["result"].match?(/\b(untyped|void|bot)\b/)
      if reasons.empty?
        active[key]=fact
      else
        pending[key]=reasons
      end
    end
    closed=coverage && pending.empty?
    {active:active,pending:pending,coverage:coverage,
     owners:closed ? active.values.flat_map{|x|x["owners"]}.uniq : nil,
     results:closed ? active.values.map{|x|x["result"]}.uniq : nil}
  end
end
if __FILE__==$0
  input,out=ARGV
  proof=JSON.parse(File.read(input))
  entries=proof.fetch("branches")
  raise unless entries.size==2
  cases=proof.fetch("rows").map do |row|
    paths=row.fetch("paths")
    raise unless paths.size==entries.size
    alts=entries.zip(paths).to_h.transform_values do |path|
      { "owners"=>path.fetch("method_decls"),"result"=>path.fetch("return_type"),
        "requires"=>["storage"] }
    end
    entries.each_with_index do |entry,index|
      deps=alts[entry]["requires"]
      next if row["method"]=="http"
      deps.concat(["host","port",entry+".start"])
      deps<<entry+".request_get" if %w[request_get read_body].include?(row["method"]) || index==0
      deps<<entry+".read_body" if row["method"]=="read_body" || index==1
    end
    # Both branches execute both inner calls. Standard request_get returns
    # the response independently of the result of read_body. The fixture
    # returns the block's result, so start depends on the deepest yield.
    alts[entries.last]["requires"]<<entries.last+".request_get" if row["method"]=="start"
    joint=PathUnion.derive(entries,alts,coverage:true)
    raise unless joint[:results].join(" | ")==row.fetch("conditional_return")
    open=PathUnion.derive(entries,alts,coverage:false)
    raise if open[:results] || open[:active].size!=2
    missing=PathUnion.derive(entries,alts.except(entries.first),coverage:true)
    raise if missing[:owners] || missing[:active].size!=1
    losses=alts.values.flat_map{|v|v["requires"]}.uniq.to_h do |lost|
      held=PathUnion.derive(entries,alts,coverage:true,lost:[lost])
      raise if held[:results] || held[:owners]
      raise unless held[:active].size==(entries.any?{|e|lost.start_with?(e+".")} ? 1 : 0)
      [lost,held]
    end
    [row.fetch("method"),{joint:,open:,missing:,losses:}]
  end.to_h
  File.write(out,JSON.pretty_generate({source:Digest::SHA256.file(input).hexdigest,cases:,verified:false,rename:false}))
end
