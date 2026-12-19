require "json"
require "digest"
ledger,slots,running,out=ARGV
gap=JSON.parse(File.read(ledger))
raise unless gap.fetch("slots")==Digest::SHA256.file(slots).hexdigest
table=File.readlines(slots,chomp:true).map { |l| l.split("\t") }
raise unless table.size==943 && table.map { |r| r.take(4) }.uniq.size==943
links=File.readlines(running,chomp:true).drop(2).map { |l| l.split("\t",-1) }.to_h { |r| [r.take(4),r] }
held=gap.fetch("matched").flat_map do |key,types|
  types.map do |slot,t|
    raise unless table.include?([*key,slot,t])
    id=[*key,slot=="result" ? "return" : slot.delete_prefix("param:")]
    peer=links[id]
    raise if peer && peer[6]!=t
    {key:id,conditional:t,delta:peer&.fetch(4),peer:peer&.fetch(8),verified:false,
     reason:"shared undeclared definition diagnostic; declared body owner unconfirmed"}
  end
end
raise unless held.size==37 && held.map { |r| r[:key] }.uniq.size==37
p [held.size,held.count { |r| r[:delta] },held.count { |r| !r[:peer].to_s.empty? }]
File.write(out,JSON.pretty_generate(denominator:table.size,held:held,decision:"428 19:10",rename:false,
  inputs:[ledger,slots,running].map { |f| Digest::SHA256.file(f).hexdigest }))
