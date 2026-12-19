require "json"
require "digest"
root = ARGV.fetch(0)
system(RbConfig.ruby, "#{__dir__}/job47.rb",root,exception:true)
held = ENV.fetch("HOLD","").split(",")
file = "#{root}/sig/sigfactory/hotspot_doc.rbs"
term = "#{root}/sig/sigfactory/hotspot_term.rbs"
text = File.read(file)
weights = %w[known_weights stable_hash closed_build]
ids = %w[integer_id standard_pluck closed_build persisted_comment closed_enqueue no_external_sync]
if !weights.intersect?(held)
  raise unless File.read(term).match?(/^  def self.weights: .* -> ::Hash\[::String, ::Float\]$/)
  text.sub!(/^(  def self.build_all: .*?)untyped weights/) { $1 + "::Hash[::String, ::Float] weights" } or raise
  unless held.include?("closed_recalculate")
    text.sub!("recalculate: (untyped weights", "recalculate: (::Hash[::String, ::Float] weights") or raise
  end
end
unless ids.intersect?(held)
  text.sub!("untyped bad_ids", "(::Set[::Integer] | ::Array[::Integer]) bad_ids") or raise
end
File.write(file,text)
File.write("#{root}/weights49-proof.json", JSON.pretty_generate({
  held:,weights:,ids:,recalculate: weights + ["closed_recalculate"],pin: Digest::SHA256.file(term).hexdigest
}))
