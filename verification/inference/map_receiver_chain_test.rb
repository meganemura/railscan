# frozen_string_literal: true
require_relative "map_receiver_chain"
require_relative "batch_hash_argument"
schema = SchemaPairs.schema(File.read(ARGV.pop))
_,_,rows,models = TailComposition.inventory(*ARGV)
_,_,results = IndependentSignatures.solve(rows,models,ARGV.last)
proofs = rows.values.filter_map { MapReceiverChain.chain(_1,rows,models,results) }
p proofs.map { [_1[:key],_1[:inner][:element],_1[:types]] }
raise unless proofs.size == 1
bindings = models.to_h { |m| [m,m.gsub(/([a-z])([A-Z])/,'\1_\2').downcase.sub(/y$/,"ie")+"s"] }
seeds = SchemaPairs.solve(rows,bindings,schema).last
sites = rows.values.flat_map { MapReceiverChain.specialize(proofs.first,_1,rows,models,seeds) }
p sites.map { [_1[:input],_1[:arguments].keys,_1[:first]] }
sites.each { puts JSON.generate(_1) }
raise unless sites.size == 2 && sites.all? { _1.dig(:arguments,:weights,:types) == ["::Hash[::String, ::Float]"] }
raise unless sites.map { _1[:first] }.compact == [["::HotspotDoc","nil"]]
raise unless rows.values.flat_map { MapReceiverChain.specialize(proofs.first,_1,rows,models,{}) }.all? { _1[:arguments].empty? }
raise if MapReceiverChain.chain(rows.fetch(proofs.first[:key]),rows,models,{})
forward = sites.filter_map { BatchHashArgument.forward(_1,rows) }
batches = rows.values.flat_map { BatchHashArgument.batches(_1,rows,models,seeds) }
p [forward.size,batches.size]
(forward+batches).each { |e| puts JSON.generate(e) }
raise unless forward.size == 2 && batches.size == 1
raise unless (forward+batches).all? { |e| e[:formal] == :weights && e[:types] == ["::Hash[::String, ::Float]"] }
raise unless (forward+batches).map { _1[:context] }.uniq.size == 3
source = rows.fetch(proofs.first[:key])[:path]
["weights = nil; doc.recalculate(weights)","doc.recalculate(external)"].each do |replacement|
  edited = File.read(source).sub("doc.recalculate(weights)",replacement)
  local = NormalTailGraph.index(source=>edited)
  raise unless local.values.flat_map { BatchHashArgument.batches(_1,rows.merge(local),models,seeds) }.empty?
end
