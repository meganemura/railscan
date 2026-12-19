require "digest"
def read(path,digest)
  raise unless Digest::SHA256.file(path).hexdigest == digest
  rows = File.readlines(path,chomp:true).drop(1).map { |l| l.split("\t",-1) }
  raise unless rows.map { |r| r.first(4) }.uniq.size == rows.size
  rows
end
base = read(ARGV.fetch(0),"9ea193f98508bc21613b3682b50170ed74f822df90184ed89b7bac309efdb0d4")
proposal = read(ARGV.fetch(1),"d221254cae36b88a30d2208e57b1856aa395cbbf9586452527bb93bae74c473f")
by_id = proposal.to_h { |r| [r.first(4),r[4]] }
raise unless by_id.size == 292 && base.size == 943
changes = []
puts %w[owner singleton name slot type].join("\t")
base.each_with_index do |r,i|
  t = by_id.delete(r.first(4))
  if r[4] == "untyped" && t
    changes << i+2
    r[4] = t
  end
  puts r.join("\t")
end
raise unless changes.size == 188 && by_id.empty?
warn "proposal rows: #{changes.size}"
