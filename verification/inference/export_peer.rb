# frozen_string_literal: true
require_relative "peer_transfer"
ledger,list,app,dir,out = ARGV
d = JSON.parse(File.read(ledger))
header,_,*rows = File.readlines(list,chomp:true).map { _1.split("\t",-1) }
raise unless header == ["boot",d.fetch("boot")]
slots = rows.select { _1[7]=="gain" && _1.last=="pending" }
entries = slots.map do |slot|
  e = d.fetch("evidence").find { _1["key"]==[slot[0].delete_prefix("::"),slot[1]=="true" ? "singleton" : "instance",slot[2]] }
  raise unless e && slot[5]=="P"+Digest::SHA256.hexdigest(JSON.generate(e))[0,16]
  e
end.uniq
sources = entries.map { _1["origin"].fetch("path") }.uniq.to_h { [_1,d.fetch("sources").fetch(_1)] }
sources["Gemfile.lock"] = Digest::SHA256.file(File.join(app,"Gemfile.lock")).hexdigest
api = %w[node_contract.rbs range_slice.rbs].to_h { [_1,File.read(File.join(dir,_1))] }
File.write(out,JSON.generate({boot:d.fetch("boot"),sources:,rows:entries,slots:,api:}))
