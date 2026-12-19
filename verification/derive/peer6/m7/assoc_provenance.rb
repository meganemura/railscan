require_relative "concern_read"

dir = ARGV.fetch(0)
read = ->(name) { File.read("#{dir}/#{name}.rbs") }
parts = %w[delegated open_hosts writes dirty job assoc poly]
sources = parts.to_h { |k| [k,read.call(k)] }
{"poly_cache"=>"poly_all","assoc_chain0"=>"poly_cache"}.each do |file,base|
  raw = read.call(file)
  prefix = read.call(base)
  raise file unless raw.start_with?(prefix)
  sources[file] = raw.delete_prefix(prefix)
end
final = read.call("assoc_chain0")
raise unless Digest::SHA256.hexdigest(final) == "fa80127711f5c59d743fff2ba6e895c51712f479a380e2a4956be4d017ee3258"
groups = sources.transform_values { |s| decode(s) }
proofs = groups.transform_values { |rows| rows.to_h { |row| [row.take(3), row.last] } }
raise unless groups.all? { |k,rows| rows.size == proofs[k].size }
observed = decode(final)
raise unless observed.map { |r| r.take(3) }.uniq.size == observed.size
raise unless observed.sort == groups.values.flatten(1).uniq.sort
hashes = sources.transform_values { |s| Digest::SHA256.hexdigest(s) }
manifest = observed.map do |row|
  origins = proofs.filter_map { |k,h| k if h[row.take(3)] == row.last }
  raise if origins.empty?
  {member:row, origins:origins}
end
duplicates = manifest.select { |r| r[:origins].size > 1 }
raise unless duplicates.size == 1 && duplicates.first[:member].take(2) == ["::Comment","hat_previously_changed?"]
File.write("#{dir}/assoc_manifest.json",JSON.generate({file: Digest::SHA256.hexdigest(final), hashes:, manifest:}))
p manifest.map { |r| r[:origins] }.tally
File.write("#{dir}/assoc_origins.json",JSON.generate(manifest.map { |r| r[:origins] }))
