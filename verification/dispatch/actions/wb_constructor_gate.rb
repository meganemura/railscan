require "tmpdir"
require "json"
require "digest"

# Replay the source-pinned consumer, never depend on the selected tuple length.
root,left,right,ledger,rbs,out=ARGV
rows=Dir.mktmpdir do |dir|
  replay=File.join(dir,"consumer")
  raise unless system(Gem.ruby,File.join(__dir__,"wb_array_consumer.rb"),root,left,right,ledger,rbs,replay)
  JSON.parse(File.read(replay)).fetch("rows").to_h{|r| [r.fetch("key"),r]}
end
hold=ENV.fetch("HOLD","").split(",")
deps={
  input:%w[171 hash_guard dispatch filter],
  hosts:%w[171 hash_guard dispatch filter 177 lookup fallback select empty],
  record:%w[171 hash_guard dispatch filter 177 191 lookup fallback select empty string record prefix],
  result:%w[171 hash_guard dispatch filter map constructor freeze]
}
facts={}
deps.each do |key,ids|
  missing=ids & hold
  ids.grep(/^\d+$/).each do |id|
    missing |= rows.fetch(id).fetch("missing")
  end
  facts[key]={requires:ids,missing:missing,active:missing.empty?}
end

# Abstract image of the seven decoded input arms before and after the guard.
arms={"nil"=>[], "array"=>%w[nil array object string integer float bool],
      "object"=>["pair"], "string"=>["string"], "integer"=>["integer"],
      "float"=>["float"], "bool"=>["bool"]}
if facts[:input][:active]
  facts[:input][:images]=arms.transform_values{|v| {yield:v,survive:v & ["object"]}}
  facts[:input][:after_guard]="::Hash[::String, ::document_value]"
end
if facts[:hosts][:active]
  facts[:hosts][:necessary]="selected host conversion yields at least one element; [] suppresses fallback"
end
if facts[:record][:active]
  facts[:record][:records_before_map]=rows.fetch("171").fetch("normal_result")
  raise unless facts[:record][:records_before_map]
end
if facts[:result][:active]
  facts[:result][:normal]="non-array => []; array => length <= number of object elements"
end
File.write(out,JSON.pretty_generate({
  ledger:Digest::SHA256.file(ledger).hexdigest,source:JSON.parse(File.read(ledger)).fetch("sha"),
  signatures:Digest::SHA256.file(File.join(rbs,"embed_provider.rbs")).hexdigest,
  requires:"same pinned source and dispatch, closed JSON, ordinary core conversions and iteration, no mutation or nonlocal control, existing record contract",
  facts:facts,verified:false,rename:false}))
p facts.transform_values{|f|f[:active]}
