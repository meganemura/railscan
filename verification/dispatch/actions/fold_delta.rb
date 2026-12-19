require "json"
require "rbs"

# Match the checker's record rendering, including order and optional key syntax.
delta,proof=ARGV.map { JSON.parse(File.read(_1)) }
raise unless %w[missing added errors_added errors_removed].all? { delta.fetch(_1).empty? }
p delta.fetch("drift").map { |site,a,b|
  raise unless a.except("return_type")==b.except("return_type")
  hits=proof.fetch("plans").filter_map do |plan|
    type=RBS::Parser.parse_type(plan.fetch("to"),require_eof:true)
    key,record=type.args
    next unless RBS::Types::Record===record
    key=RBS::Types::Optional===key ? "(#{key.type} | nil)" : key.to_s
    fields=record.fields.sort.map { |name,t| ":#{name} => #{t}" }
    value="{ #{fields.join(', ')} }"
    output="::Hash[#{key}, #{value}]"
    owner,_,method=plan.fetch("key")
    ids=a.fetch("method_decls")
    before=plan.fetch("from")
    if ids==[owner+"."+method]
      role="return"
    else
      edge=plan.fetch("edges").find { |e| e["site"].values_at(0,2,3,4)==site && e["candidates"]==ids }
      next unless edge
      case ids
      when ["::Enumerable#each_with_object"]
        role="accumulator"
      when ["::Hash#[]="]
        role="assignment"
        before=edge.fetch("original")
        output=value
      else
        next
      end
    end
    role if a["return_type"]==before && b["return_type"]==output
  end
  raise site.inspect unless hits.size==1
  hits.first
}.tally
