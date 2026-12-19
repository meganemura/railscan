require_relative "wb_variable_delta"
require "digest"
out,*paths=ARGV
raise unless paths.size==10
base,all,withdraw,combined=paths.take(8).each_slice(2).with_index.map do |pair,index|
  rows=pair.each_with_index.map do |path,engine|
    d=JSON.parse(File.read(path))
    %w[missing added held drift].each{|k|raise k unless d.fetch(k).empty?}
    removed,other=d.fetch("errors_removed").partition{|(_,diag),_|diag["code"]=="Ruby::FallbackAny"}
    raise unless removed.sum(&:last)==(index==3 && engine==1 ? 5 : 0)
    raise unless normalized(d.fetch("errors_added"))==normalized(other)
    d.fetch("gains").sort_by(&:to_s)
  end
  raise unless rows.first==rows.last
  rows.first
end
raise unless all-base==(all-base).select{|r|r.last=="delete_all"} && (all-base).size==2
raise unless all.map(&:last).tally=={"delete_all"=>6,"update_all"=>11,"=="=>5}
raise unless withdraw==base.select{|r|r.last=="delete_all"} && withdraw.size==4
raise unless combined.size==147 && (all-combined).empty?
targets=combined.to_h{|k|[k,true]}
results=paths.last(2).map do |path|
  JSON.parse(File.read(path)).fetch("files").flat_map do |f|
    next [] unless f["kind"]=="ruby"
    f.fetch("calls").filter_map do |r|
      key=[f["path"],*r.values_at("start","end","method_name")]
      next unless targets.key?(key)
      raise unless r["kind"]=="typed" && !r.fetch("return_type").match?(/\b(untyped|void|bot)\b/)
      [key,r["method_decls"],r["return_type"]]
    end
  end.sort_by(&:to_s)
end
raise unless results.first==results.last && results.first.size==147
File.write(out,JSON.generate({calls:results.first,withdraw_update_retained:withdraw,proxy:all-base,
  verified:false,rename:false,inputs:paths.map{|p|Digest::SHA256.file(p).hexdigest}}))
