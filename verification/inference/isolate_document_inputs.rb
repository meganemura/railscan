# Keep premises in the ledger while withholding checker projections on conflicting sites.
require "json"
require "digest"
base,full,file,out = ARGV
before,after = [base,full].map { JSON.parse(File.read(_1)) }
raise unless before.values_at("boot","sources")==after.values_at("boot","sources")
sig = File.read(file)
withheld = []
after["evidence"].each do |row|
  flow = row.dig("origin","document_flow")
  next unless flow && flow["chain"].last(2).include?(row["key"].last)
  name = row["key"].last
  old = row["after"]
  raise unless old.include?("(::document_value ") && sig.lines.one? { _1.include?("def self.#{name}:") && _1.end_with?(old+"\n") } && sig.scan(old).size==1
  fresh = old.sub("(::document_value ","(untyped ")
  prior = before["evidence"].find { _1["key"]==row["key"] }
  original = prior ? prior.fetch("after") : row.fetch("before")
  raise unless original.include?("(untyped ")
  withheld << row["key"]
  flow["withheld"] = {signature:old,reason:"Kernel.Array singleton selection",ledger:Digest::SHA256.file(full).hexdigest}
  sig = sig.sub(old,fresh)
  row["after"] = fresh
end
raise unless withheld.size==2
Dir.mkdir(out)
File.write(File.join(out,File.basename(file)),sig)
File.write(out+".json",JSON.generate(after))
p withheld
